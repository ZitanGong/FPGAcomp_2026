"""Resolve local tools without tying a build to one developer's machine."""
import os
from pathlib import Path
import shutil


def gowin(path=None):
    explicit = path or os.environ.get('GOWIN_SH')
    if explicit:
        result = Path(explicit).expanduser().resolve()
        if not result.is_file():
            raise FileNotFoundError(f'Gowin executable does not exist: {result}')
        return result
    found = shutil.which('gw_sh')
    if found:
        return Path(found).resolve()
    for drive in ('E', 'D', 'C'):
        for folder in ('Program Files/Gowin', 'Gowin'):
            base = Path(f'{drive}:/{folder}')
            for candidate in sorted(base.glob('Gowin_*/IDE/bin/gw_sh.exe'), reverse=True):
                if candidate.is_file():
                    return candidate.resolve()
    raise FileNotFoundError('Set GOWIN_SH or pass --gowin with the path to gw_sh.exe')
