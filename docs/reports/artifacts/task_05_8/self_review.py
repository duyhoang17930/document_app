import collections
import json
from pathlib import Path
import re
import subprocess

OUT=Path(__file__).resolve().parent
ROOT=OUT.parents[3]
def load(name):return json.loads((OUT/name).read_text(encoding='utf-8-sig'))
summary=load('audit_final_summary.json')
cases=load('canonical_current_cases.json')
reports=[ROOT/'docs/reports'/x for x in ['documentapp_task_05_8_full_reaudit_report.md','documentapp_task_05_8_issue_register.md','documentapp_task_05_8_release_checklist.md']]
checks={}; missing=[]; whitespace=[]
for path in reports:
    text=path.read_text(encoding='utf-8')
    for number,line in enumerate(text.splitlines(),1):
        if line.rstrip()!=line:whitespace.append(f'{path.name}:{number}')
    for target in re.findall(r'\[[^\]]+\]\(([^)]+)\)',text):
        if '://' in target or target.startswith('#'):continue
        if not (path.parent/target.split('#')[0]).exists():missing.append({'report':path.name,'target':target})
checks['reportLinksExist']=not missing
checks['reportTrailingWhitespaceAbsent']=not whitespace
main=reports[0].read_text(encoding='utf-8')
checks['requiredSections1to23']=re.findall(r'^## (\d+)\.',main,re.M)==[str(x) for x in range(1,24)]
register=reports[1].read_text(encoding='utf-8')
checks['uniqueRAIds01to06']=re.findall(r'^## (RA-\d\d)',register,re.M)==[f'RA-{x:02}' for x in range(1,7)]
checks['FAIds01to15Present']=all(f'| FA-{x:02} |' in register for x in range(1,16))
checks['caseCountMatches']=len(cases)==summary['execution']['caseRecords']
checks['statusTotalsMatch']=all(sum(x['status']==status for x in cases)==summary['execution'][status] for status in ['PASS','FAIL','SKIPPED','BLOCKED'])
duplicates=[x for x,n in collections.Counter((x['suite'],x['name']) for x in cases).items() if n>1]
checks['noDuplicateSuiteNameCases']=not duplicates
checks['headlineCountsMatch']=f"**{summary['execution']['PASS']} PASS, {summary['execution']['FAIL']} FAIL, {summary['execution']['SKIPPED']} SKIPPED, {summary['execution']['BLOCKED']} BLOCKED**" in main
checks['sourceUnchanged']=summary['sourceIntegrity']['unchanged']
for log in ['android_profile','thumbnail_production_profile','native_print_ui','native_settings_profile','settings_picker']:
    checks[f'{log}_exitZero']=(OUT/f'{log}_exit_code.txt').read_text(encoding='utf-8-sig').strip()=='0'
checks['hostFailuresPreserved']=(OUT/'host_exit_code.txt').read_text(encoding='utf-8-sig').strip()=='1'
checks['diffWhitespaceCheckPass']=(OUT/'git_diff_check_exit_code.txt').read_text(encoding='utf-8-sig').strip()=='0'
before=(OUT/'git_diff_before.patch').read_text(encoding='utf-8-sig').replace('\r\n','\n')
after=subprocess.check_output(['git','diff','--binary'],cwd=ROOT).decode('utf-8').replace('\r\n','\n')
checks['trackedDiffTextIdentical']=before==after
result={'checks':checks,'allPassed':all(checks.values()),'missingLinks':missing,'trailingWhitespace':whitespace,'duplicateCases':duplicates,
 'note':'Mechanical report/evidence consistency only; scope/claims were reviewed manually. Does not turn skipped/blocked work into PASS.'}
(OUT/'final_self_review.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(result,ensure_ascii=False,indent=2))
if not result['allPassed']:raise SystemExit(1)
