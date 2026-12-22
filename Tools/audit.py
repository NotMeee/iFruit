"""Check the Git index without printing matched secrets. Run after git add."""
import hashlib
import io
import json
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parent.parent
WEIGHTS = 'Media/Street.mlpackage/Data/com.apple.CoreML/weights/weight.bin'
PINS = {
    WEIGHTS: '6954493a748e91d86bfce55a276f7a1212c9ca012aa0e3a4085fbcef76b359e2',
    'Media/Street.mlpackage/Data/com.apple.CoreML/model.mlmodel':
        'c1724c66027af4fbffc611f561dbf04e573225944c16b07a3f8e7aaa3413550f',
    'Media/Targets.txt': 'c5daf92b93af5e8a7a4a79d4d9511b251822a8293d24d31ab7c54e5896295fe1',
}
TOP = {'.gitattributes', '.gitignore', 'Info.plist', 'iFruit.xcconfig', 'README.md',
       'LICENSE', 'CONTRIBUTING.md', 'SECURITY.md', 'THIRD_PARTY.md'}
SUFFIXES = {
    'Phone': {'.swift'}, 'Modules': {'.swift'}, 'Tests': {'.swift'}, 'Artwork': {'.jpg', '.png'},
    'Tools': {'.py', '.swift', '.sh'}, 'iFruit.xcodeproj': {'.pbxproj', '.xcscheme'},
    'Media': {'.bin', '.mlmodel', '.jpg', '.png', '.mp4', '.wav', '.txt', '.xcprivacy', '.json'},
    'docs': {'.md', '.jpg', '.png'},
}
RULES = {
    'local path': rb'/(?:Users|home|Volumes)/[^\s/]+/|/var/[f]olders/|[A-Za-z]:\\Users\\',
    'local host': rb'(?i)\b(?:[l]ocalhost|127\.0\.0\.1|192\.168\.\d+\.\d+)\b',
    'provider credential': rb'(?:gh[pousr]_|github_pat_|glpat-|xox[baprs]-|sk-(?:proj-)?)[a-zA-Z0-9_-]{18,}|(?:AKIA|ASIA)[A-Z\d]{16}',
    'embedded key': rb'-----BEGIN (?:[A-Z ]+ )?PRIVATE KEY-----|https?://[^/\s]+:[^/\s]+@',
    'access header': rb'(?i)\b(?:bearer|basic)\s+[A-Za-z0-9_+/=.-]{16,}',
    'literal credential': rb'''(?i)\b(?:password|secret|token|api[_-]?key|auth[_-]?key|access[_-]?key)\s*["']?\s*[:=]\s*["'][^"'\r\n]{6,}''',
    'email': rb'[a-zA-Z0-9_+.-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}',
    'device or team': rb'(?i)\b[0-9a-f]{8}-[0-9a-f]{16}\b|DEVELOPMENT_TEAM\s*=\s*"?[a-zA-Z0-9]{10}',
    'phone-like number': rb'(?<![0-9a-zA-Z])1[3-9][0-9]{9}(?![0-9a-zA-Z])',
}
PATTERNS = {label: re.compile(pattern) for label, pattern in RULES.items()}


def check_media(path, data):
    if path.suffix in {'.jpg', '.png'}:
        from PIL import Image
        with Image.open(io.BytesIO(data)) as image:
            if image.getexif() or set(image.info) & {'xmp', 'exif', 'comment', 'XML:com.adobe.xmp'}:
                yield 'image metadata'
            if getattr(image, 'text', {}):
                yield 'embedded text'
        if path.suffix == '.jpg' and not data.endswith(b'\xff\xd9'):
            yield 'JPEG trailing data'
    if path.suffix == '.mp4' and any(k in data for k in (b'\xa9xyz', b'location.ISO6709', b'\xa9ART', b'\xa9cmt')):
        yield 'video metadata'


def check(path, data, mode):
    name = str(path)
    if mode not in ('100644', '100755') or any(p in ('xcuserdata', '.build', '.git') for p in path.parts):
        yield 'non-file or user state'
    if name not in TOP and path.suffix not in SUFFIXES.get(path.parts[0], set()):
        yield 'unexpected path'
    if name in PINS and hashlib.sha256(data).hexdigest() != PINS[name]:
        yield 'model or target digest changed'
    if path.suffix in {'.bin', '.mlmodel'} and name not in PINS:
        yield 'unknown binary'
    if path.suffix == '.json':
        if path.name not in ('Contents.json', 'Manifest.json', 'CityStyle.json', 'sm_feed.json'):
            yield 'unexpected JSON, possibly runtime data'
        json.loads(data)
    if name == WEIGHTS:
        return  # Large binary is pinned byte-for-byte above.
    if path.suffix in {'.jpg', '.png', '.mp4', '.wav', '.mlmodel'}:
        if PATTERNS['local path'].search(data) or PATTERNS['provider credential'].search(data):
            yield 'suspicious binary marker'
        yield from check_media(path, data)
        return
    data.decode('utf-8')
    for label, regex in PATTERNS.items():
        if regex.search(data):
            yield label


def main():
    try:
        import PIL  # noqa: F401
    except ImportError:
        sys.exit('Install Pillow to inspect image metadata.')
    entries = subprocess.check_output(['git', 'ls-files', '--stage', '-z'], cwd=ROOT).split(b'\0')
    seen = set()
    issues = []
    # Read Git blobs, including staged changes hidden by later working-tree edits.
    with subprocess.Popen(['git', 'cat-file', '--batch'], cwd=ROOT, stdin=subprocess.PIPE, stdout=subprocess.PIPE) as proc:
        try:
            for entry in filter(None, entries):
                spec, raw = entry.split(b'\t', 1)
                mode, oid, stage = spec.split()
                if stage != b'0':
                    sys.exit('Resolve index conflicts first.')
                path = PurePosixPath(raw.decode('utf-8'))
                proc.stdin.write(oid + b'\n')
                proc.stdin.flush()
                _, kind, size = proc.stdout.readline().split()
                data = proc.stdout.read(int(size))
                if kind != b'blob' or proc.stdout.read(1) != b'\n':
                    sys.exit('Unexpected Git object.')
                try:
                    issues.extend((path, label) for label in check(path, data, mode.decode('ascii')))
                except (OSError, ValueError, SyntaxError):
                    issues.append((path, 'invalid data'))
                seen.add(str(path))
        finally:
            proc.stdin.close()
    if proc.returncode:
        sys.exit('Git object read failed.')
    for path in sorted((set(PINS) | {'LICENSE', 'README.md', 'Media/MapLibre-License.txt', 'Media/Credits.txt'}) - seen):
        issues.append((path, 'required file missing'))
    for path, label in issues:
        print(path, '—', label, file=sys.stderr)
    if issues:
        sys.exit(f'Review {len(issues)} finding(s) before sharing.')
    print(f'Checked {len(seen)} indexed files. Review screenshots and content separately.')


if __name__ == '__main__':
    main()
