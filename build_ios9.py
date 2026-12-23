"""Run python3 build_ios9.py with SDKROOT pointing to the original iOS 9.3 SDK."""
import os
from pathlib import Path
import re
import shutil
import tempfile

import build

ARCHS = re.compile(r'(?m)^([ \t]*(?:-\s+)?archs:\s*)\[([^\]]*)\]')
EXTRA = "_memchr _memcmp _memcpy _memmove _memset _memccpy _memset_pattern4 _memset_pattern8 _memset_pattern16 _strchr _strcmp _strncmp _bzero".split()


def device_only(text):
    # The iOS 9.3 TAPI v1 format groups symbols by architecture.
    def filter_group(match):
        keep = [a.strip() for a in match[2].split(',')
                if a.strip() not in ('i386', 'x86_64', '')]
        return match[1] + '[ ' + ', '.join(keep) + ' ]'

    result = ARCHS.sub(filter_group, text)
    # Drop simulator-only export groups including their symbols.
    return re.sub(r'(?m)^[ \t]+- archs:\s*\[ *\][^\n]*\n(?:(?![ \t]*- archs:)[ \t]+[^\n]*\n)*',
                  '', result)


def prepare_sdk(source, dest):
    source = source.resolve()
    if not (source / 'usr/lib/libSystem.B.tbd').is_file():
        raise ValueError(f'Expected iOS 9.3 libSystem.B.tbd under {source}')
    if dest.resolve().is_relative_to(source):
        raise ValueError('Choose a temporary directory outside the SDK')
    shutil.copytree(source, dest, symlinks=True)
    for path in dest.rglob('*.tbd'):
        if path.is_symlink() or not path.is_file():
            continue
        original = path.read_text()
        fixed = device_only(original)
        if fixed != original:
            path.chmod(0o644)
            path.write_text(fixed)

    lib = dest / 'usr/lib'
    system = lib / 'system'
    if not system.resolve().is_relative_to(dest.resolve()):
        raise ValueError('Unexpected external SDK system directory')
    system.mkdir(exist_ok=True)
    system.chmod(0o755)
    root = lib / 'libSystem.B.tbd'
    if root.is_symlink():
        raise ValueError('Expected a regular libSystem.B.tbd file')
    text = root.read_text()
    match = ARCHS.search(text)
    if not match or 'armv7' not in match[2].replace(' ', '').split(','):
        raise ValueError('Expected iOS 9.3 armv7 architecture list')
    archs = match[2].strip()
    for name in sorted(set(re.findall(r'/usr/lib/system/([\w.-]+)\.dylib', text))):
        stub = system / (name + '.tbd')
        if stub.exists() or (system / (name + '.dylib')).exists():
            continue
        with stub.open('x') as out:
            out.write(f'---\narchs: [ {archs} ]\nplatform: ios\n'
                      f'install-name: /usr/lib/system/{name}.dylib\nexports: []\n...\n')
        print('Added SDK stub:', stub.name, flush=True)

    symbols = re.search(r'\bsymbols:\s*\[([^\]]*)\]', text)
    if not symbols:
        raise ValueError('Unexpected libSystem export format')
    names = [s.strip() for s in symbols[1].split(',') if s.strip()]
    names.extend(s for s in EXTRA if s not in names)
    text = text[:symbols.start(1)] + ' ' + ', '.join(names) + ' ' + text[symbols.end(1):]
    root.chmod(0o644)
    root.write_text(text)
    alias = lib / 'libSystem.tbd'
    if not alias.is_symlink():
        if alias.exists():
            alias.chmod(0o644)
        alias.write_text(text)


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as tmp:
        sdk = Path(tmp) / 'iPhoneOS9.3.sdk'
        prepare_sdk(Path(os.environ.get('SDKROOT', 'iPhoneOS9.3.sdk')), sdk)
        os.environ['SDKROOT'] = str(sdk)
        build.build()
