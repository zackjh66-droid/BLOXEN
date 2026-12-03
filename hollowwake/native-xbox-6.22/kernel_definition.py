import sys
from pathlib import Path
from prepare_client import FILE_CALLS,WIN32_ROUTES,KERNEL_SYMBOLS,NATIVE_ADAPTERS
p=Path(sys.argv[1]);p.parent.mkdir(parents=True,exist_ok=True)
if p.exists():raise ValueError('Fresh kernel definition required')
p.write_text('LIBRARY HWKX622.dll\nEXPORTS\n'+'\n'.join(' '+n+'='+('HW622_'+n if n in FILE_CALLS or n in NATIVE_ADAPTERS else(WIN32_ROUTES[n][:-4]+'.'+n if n in WIN32_ROUTES else'kernelx.'+n))for n in KERNEL_SYMBOLS)+'\n')
