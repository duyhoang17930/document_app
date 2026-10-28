import csv
import hashlib
import io
import json
from pathlib import Path
import re
import sys
import subprocess

ROOT = Path(r'D:\FAU_App\DocumentApp\document_app')
OUT = ROOT / 'docs/reports/artifacts/task_05_8'

def read(path):
    data = Path(path).read_bytes()
    return data.decode('utf-16' if data[:2] in (b'\xff\xfe', b'\xfe\xff') else 'utf-8-sig', errors='replace')

def dump(name, obj):
    (OUT / name).write_text(json.dumps(obj, ensure_ascii=False, indent=2), encoding='utf-8')

def suite_name(path):
    text = path.replace('\\', '/')
    marker = '/test/'
    return 'test/' + text.split(marker, 1)[1] if marker in text else text.rsplit('/', 1)[-1]

def events(name):
    tests, suites, done, errors, cases = {}, {}, None, [], []
    for line in read(OUT / name).splitlines():
        try: e = json.loads(line)
        except (ValueError, TypeError): continue
        if not isinstance(e, dict): continue
        kind = e.get('type')
        if kind == 'suite': suites[e['suite']['id']] = e['suite']['path']
        elif kind == 'testStart': tests[e['test']['id']] = e['test']
        elif kind == 'error': errors.append(e)
        elif kind == 'done': done = e
        elif kind == 'testDone' and not e.get('hidden', False):
            test = tests.get(e['testID'], {})
            cases.append(dict(id=e['testID'], suite=suite_name(suites.get(test.get('suiteID'), '')),
                name=test.get('name', ''), status='SKIPPED' if e.get('skipped') else 'PASS' if e['result']=='success' else 'FAIL',
                skipReason=test.get('metadata',{}).get('skipReason'),
                errors=[x.get('error') for x in errors if x.get('testID')==e['testID']]))
    summary = dict(cases=len(cases), **{s:sum(x['status']==s for x in cases) for s in ['PASS','FAIL','SKIPPED']},
        suites=len(suites), runnerDone=done, failures=[x for x in cases if x['status']=='FAIL'], errors=errors)
    return cases, summary

for label in ['host', 'historical_probes', 'exploratory', 'storage_test_retry', 'new_probes_historical_source', 'default_preferences', 'settings_picker']:
    path = OUT / f'{label}_events.jsonl'
    if not path.exists(): continue
    cases, summary = events(path.name)
    dump(f'{label}_cases.json', cases)
    dump(f'{label}_summary.json', summary)
    with (OUT/f'{label}_cases.csv').open('w',newline='',encoding='utf-8-sig') as f:
        writer=csv.DictWriter(f,fieldnames=['id','suite','name','status','skipReason','errors']);writer.writeheader();writer.writerows(cases)
    print(label, {k:summary[k] for k in ['cases','PASS','FAIL','SKIPPED','suites','runnerDone']})
    if label=='host':
        old=list(csv.DictReader(io.StringIO(read(ROOT/'docs/reports/artifacts/full_application_audit/test_cases.csv'))))
        previous={(suite_name(x['suite']), x['name'].replace('\r\n','\n')):x for x in old}
        current={(x['suite'],x['name']):x for x in cases}
        changes=[{'suite':k[0],'name':k[1],'old':v['status'],'current':current[k]['status']} for k,v in previous.items() if k in current and v['status']!=current[k]['status']]
        dump('historical_host_comparison.json',dict(matched=len(previous.keys()&current.keys()),historicalMissing=[{'suite':k[0],'name':k[1]} for k in previous.keys()-current.keys()],
            currentNew=[{'suite':k[0],'name':k[1]} for k in current.keys()-previous.keys()],statusChanges=changes))

lcov=OUT/'coverage.lcov'
if lcov.exists():
    rows=[]; current=None
    for line in read(lcov).splitlines():
        if line.startswith('SF:'): current={'file':line[3:].replace('\\','/'),'lines':0,'hit':0}
        elif line.startswith('DA:') and current is not None:
            current['lines']+=1; current['hit']+=int(int(line.split(',')[1])>0)
        elif line=='end_of_record' and current is not None: rows.append(current); current=None
    measured=[x for x in rows if not re.search(r'\.g\.dart$|app_localizations[^/]*\.dart$',x['file'])]
    hit=sum(x['hit'] for x in measured); total=sum(x['lines'] for x in measured)
    dump('coverage_summary.json',dict(files=len(measured),hitLines=hit,measuredLines=total,linePercent=round(hit/total*100,2) if total else None,
        scope='Host LCOV measured Dart files only, excluding generated g.dart/AppLocalizations. No native/JS/device coverage implied.',filesDetail=measured))

if '--verify-source' in sys.argv:
    before=json.loads(read(OUT/'source_manifest_before.json'))
    changed=[]
    for item in before:
        file=ROOT/item['path']
        now=hashlib.sha256(file.read_bytes()).hexdigest().upper() if file.exists() else 'MISSING'
        if now != item['sha256']: changed.append({'path':item['path'],'before':item['sha256'],'after':now})
    before_paths={x['path'] for x in before}
    git_paths=subprocess.check_output(['git','ls-files','--cached','--others','--exclude-standard'],cwd=ROOT,text=True).splitlines()
    added=[x for x in git_paths if not x.startswith('docs/reports/') and x not in before_paths]
    dump('source_integrity_verification.json',dict(checkedFiles=len(before),changedFiles=changed,addedFiles=added,unchanged=not changed and not added))
    print('source_integrity',len(before),'files, changes=',len(changed))

baseline=json.loads(read(ROOT/'docs/reports/artifacts/full_application_audit/feature_inventory.json'))
features=baseline['features']
for feature in features:
    feature['sourceExistsCurrent']=(ROOT/feature['source'].split(':')[0]).exists()
    feature['verification']='Discovery/source trace only. Current execution evidence is in host_cases.csv and android_profile.log; not automatic PASS.'
routes=re.findall(r"path:\s*'([^']+)'",read(ROOT/'lib/src/navigation/app_router.dart'))
tools=re.findall(r"_ToolSpec\(\s*Icons\.[\w]+,\s*l10n\.[\w]+,\s*'([^']+)'",read(ROOT/'lib/src/screens/tools_page.dart'))
dump('feature_inventory_current.json',dict(baselineRecords=len(features),modules=len({x['module'] for x in features}),
    routeCount=len(routes),routes=routes,toolCount=len(tools),toolActions=tools,sourcePathsMissing=[x for x in features if not x['sourceExistsCurrent']],
    note='Reconciles baseline capability IDs with current router/catalog/source; 05.x adds safety behavior within existing capabilities, not new user features.',features=features))
