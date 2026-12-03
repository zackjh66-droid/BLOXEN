"""Check actual generated native proxy exports and preserved genuine providers."""
import argparse
import hashlib
import json
from pathlib import Path
import pefile
from prepare_client import FILE_CALLS,WIN32_ROUTES,KERNEL_SYMBOLS,NATIVE_ADAPTERS

def verify(client_path, proxy_path, preparation_path, report_path):
    client_data=Path(client_path).read_bytes()
    proof=json.loads(Path(preparation_path).read_text())
    if hashlib.sha256(client_data).hexdigest()!=proof['preparedSha256']:
        raise ValueError('Prepared native image hash differs')
    client=pefile.PE(data=client_data, fast_load=True)
    client.parse_data_directories(directories=[1])
    proxy=pefile.PE(str(proxy_path),fast_load=True)
    proxy.parse_data_directories(directories=[0,1])
    imports=[d for d in client.DIRECTORY_ENTRY_IMPORT if d.dll==b'HWKX622.dll']
    if len(imports)!=1:raise ValueError('Native main import not wired to own proxy')
    exports={e.name.decode('ascii'):e for e in proxy.DIRECTORY_ENTRY_EXPORT.symbols if e.name}
    names=[i.name.decode('ascii') for i in imports[0].imports]
    if set(exports)!=set(KERNEL_SYMBOLS) or len(names)!=133 or not set(names)<=set(exports):
        raise ValueError('Actual proxy export inventory differs from original imports')
    resolved=[]
    for name in KERNEL_SYMBOLS:
        exp=exports[name]
        if name in FILE_CALLS or name in NATIVE_ADAPTERS:
            if exp.forwarder or not exp.address:raise ValueError('Protected file operation lacks real implementation: '+name)
            section=proxy.get_section_by_rva(exp.address)
            if not section or not section.Characteristics&0x20000000:
                raise ValueError('File operation does not point to executable adapter code')
            resolved.append(dict(name=name,route='own-protected-file-operation' if name in FILE_CALLS else 'own-original-abi-adapter'))
        else:
            target=(WIN32_ROUTES[name][:-4] if name in WIN32_ROUTES else 'kernelx')+'.'+name
            if exp.forwarder!=target.encode():raise ValueError('Native operation does not forward to its pinned genuine provider: '+name)
            resolved.append(dict(name=name,route='genuine-win32-provider' if name in WIN32_ROUTES else 'genuine-native-provider-required'))
    deps=[dict(dll=d.dll.decode(),bindings=[i.name.decode() if i.name else '#'+str(i.ordinal) for i in d.imports]) for d in proxy.DIRECTORY_ENTRY_IMPORT]
    result=dict(build=proof['build'],mainBindingsBefore=proof['importBindingsBefore'],mainBindingsAfter=proof['importBindingsAfter'],
        wiredProxyBindings=len(resolved),protectedFileOperations=len(FILE_CALLS),genuineKernelForwarders=sum(r["route"]=="genuine-native-provider-required"for r in resolved),genuineWin32Forwarders=sum(r["route"]=="genuine-win32-provider"for r in resolved),
        proxySha256=hashlib.sha256(Path(proxy_path).read_bytes()).hexdigest(),proxyImports=deps,bindings=resolved,
        scope='Static exact native-client wiring and genuine forwarder inventory; not runtime provider availability',
        runtimeUnresolvedBindings=None,unredirectedDependenciesValidatedOnXbox=False,gameExecuted=False,xboxTested=False)
    Path(report_path).write_text(json.dumps(result,indent=2)+'\n')
    return result

if __name__=='__main__':
    p=argparse.ArgumentParser()
    for n in ('client','proxy','preparation','report'):p.add_argument(n)
    a=p.parse_args();verify(a.client,a.proxy,a.preparation,a.report)
