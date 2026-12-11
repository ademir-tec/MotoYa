"""Check MotoYa dependency boundaries using only Python's standard library."""
from pathlib import Path
import re,sys
root=Path(__file__).resolve().parents[1]
errors=[];checked=0
for package,name in [('app','motoya'),('admin','motoya_admin')]:
 lib=root/package/'lib'
 for layer in ['domain','application','data','presentation']:
  for p in (lib/layer).rglob('*.dart'):
   checked+=1
   for uri in re.findall(r"(?:import|export) ['\"]([^'\"]+)['\"]",p.read_text(encoding='utf8')):
    target=None
    if uri.startswith('package:'+name+'/'):target=lib/uri.split('/',1)[1]
    elif ':' not in uri:target=(p.parent/uri).resolve()
    if layer in ['domain','application']:
     if target:
      dest=target.relative_to(lib).parts[0]
      allowed=['domain'] if layer=='domain' else ['domain','application']
      if dest not in allowed:errors.append(f'{p.relative_to(root)} -> {uri}')
     elif not uri.startswith('dart:'):errors.append(f'{p.relative_to(root)} -> external {uri}')
    if layer=='data' and target and target.relative_to(lib).parts[0] in ['presentation','composition']:
     errors.append(f'{p.relative_to(root)} -> {uri}')
    if layer=='presentation' and (uri.startswith(('package:cloud_','package:firebase_')) or target and target.relative_to(lib).parts[0]=='data'):
     errors.append(f'{p.relative_to(root)} -> {uri}')
for layer in ['domain','application']:
 for p in (root/'functions/src'/layer).rglob('*.ts'):
  checked+=1
  for uri in re.findall(r"from ['\"]([^'\"]+)['\"]",p.read_text(encoding='utf8')):
   if uri.startswith(('firebase-','@google-cloud/')):errors.append(f'{p.relative_to(root)} -> {uri}')
   if uri.startswith('.'):
    target=(p.parent/uri).resolve();dest=target.relative_to(root/'functions/src').parts[0]
    if dest not in (['domain'] if layer=='domain' else ['domain','application']):errors.append(f'{p.relative_to(root)} -> {uri}')
if errors:
 print('Architecture violations:\n'+'\n'.join(errors));sys.exit(1)
print(f'Architecture passed: {checked} libraries checked; domain/application independent of frameworks; no UI-to-Firebase/data imports.')
