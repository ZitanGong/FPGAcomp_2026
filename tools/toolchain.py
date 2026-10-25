"""Portable tool discovery. Environment overrides take precedence over PATH."""
from pathlib import Path
import os
import shutil

ROOT = Path(__file__).resolve().parents[1]

def executable(name):
    override = os.environ.get(name.upper())
    candidates = [override] if override else []
    if name in ('iverilog', 'vvp') and os.environ.get('IVERILOG_BIN'):
        candidates += [str(Path(os.environ['IVERILOG_BIN']) / name)]
    if name == 'gw_sh' and os.environ.get('GOWIN_HOME'):
        candidates += [str(Path(os.environ['GOWIN_HOME']) / 'bin' / name)]
    candidates += [name]
    for candidate in candidates:
        found = shutil.which(candidate)
        if found:
            return Path(found)
    raise RuntimeError(f'Missing {name}: set {name.upper()} to its executable, or add it to PATH.')

class Executables:
    def __truediv__(self, name):
        return executable(name.removesuffix('.exe'))

BIN = Executables()

def primitive_library():
    explicit = os.environ.get('GOWIN_PRIM')
    if explicit:
        p = Path(explicit)
    else:
        home = os.environ.get('GOWIN_HOME')
        ide = Path(home) if home else executable('gw_sh').parent.parent
        p = ide / 'simlib/gw5a/prim_sim.v'
    if not p.is_file():
        raise RuntimeError('Missing GW5A simulation library: set GOWIN_PRIM to installed simlib/gw5a/prim_sim.v.')
    return p

def __getattr__(name):
    if name == 'PRIM':
        return primitive_library()
    raise AttributeError(name)
