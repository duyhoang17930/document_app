import hashlib
import json
from pathlib import Path

OUT=Path(__file__).resolve().parent
def load(name):return json.loads((OUT/name).read_text(encoding='utf-8-sig'))
host=load('host_cases.json')
additional_host=load('settings_picker_cases.json')
history=load('historical_probes_cases.json')
new=[x for x in load('exploratory_cases.json') if x['suite']=='audit_new_test.dart']
new+=load('default_preferences_cases.json')
android=load('android_cases.json')
for name,suite,log in [('production thumbnail profile using host-generated 12/24 MP fixtures','audit_thumbnail_production_test.dart','thumbnail_production_profile'),('profile DOCX editor to Android system print preview with a cold PDF cache miss','integration_test/word_print_e2e_android_test.dart','native_print_ui'),('native main entrypoint applies and restores settings picker selections','audit_native_settings_test.dart','native_settings_profile')]:
    code=(OUT/f'{log}_exit_code.txt').read_text(encoding='utf-8-sig').strip()
    assert code=='0',(log,code)
    android.append({'name':name,'suite':suite,'status':'PASS','evidence':f'{log}.log'})
blocked=[{'name':'thumbnail memory baseline and codec A/B profile','suite':'integration_test/document_thumbnail_memory_android_test.dart','status':'BLOCKED','evidence':'thumbnail_ab_disposition.txt','reason':'Auditor stopped unsafe legacy workload after MemAvailable=0 and swap pressure; production-only replacement retains correctness assertions.'}]
cases=host+additional_host+history+new+android+blocked
counts={key:sum(x['status']==key for x in cases) for key in ['PASS','FAIL','SKIPPED','BLOCKED']}
coverage=load('coverage_summary.json')
source=load('source_integrity_verification.json')
summary={
 'date':'2026-10-28','timezone':'Asia/Bangkok','sourceRevision':(OUT/'revision.txt').read_text(encoding='utf-8-sig').strip(),
 'mode':'STRICT AUDIT ONLY; no production/test/config/dependency changes',
 'dirtySnapshotManifestSha256':hashlib.sha256((OUT/'source_manifest_before.json').read_bytes()).hexdigest(),
 'inventory':{'baselineCapabilityRecordsReconciled':173,'modules':15,'registeredRoutes':13,'toolEntries':17,'sourcePathPresenceIsNotExecutedCoverage':True},
 'execution':{'caseRecords':len(cases),**counts,'host':{'cases':len(host),**{k:sum(x['status']==k for x in host) for k in counts}},
  'additionalHostSettingsRoute':{'cases':len(additional_host),'PASS':len(additional_host)},'android':{'cases':len(android),'PASS':len(android)},'historicalRaw':{'cases':7,'PASS':4,'FAIL':3},'newAdversarial':{'cases':len(new),'FAIL':len(new)},'unsafeBenchmark':{'cases':1,'BLOCKED':1},
  'failureClassification':{'hostLockContractFailures':2,'historicalLockOrGenericImageContractFailures':3,'newBehaviorAssertions':len(new)},
  'excluded':'Hidden setup/teardown, three semantic supplemental rechecks, five-case isolated host retry, four baseline-source diagnostic probes, benchmark samples, observer attempts, initial default-probe compile wiring error and manual screenshots are not added again.',
  'environmentBlockedGroups':['iOS runtime/build (no macOS/Xcode/device)','Physical-device verification (no Android/iOS/camera/printer hardware)']},
 'coverage':{k:coverage[k] for k in ['files','hitLines','measuredLines','linePercent','scope']},
 'findings':{'fixedVerifiedFA':3,'fixedPartiallyVerifiedFA':6,'regressedFA':1,'knownLimitationFA':1,'delegatedReleaseGates':4,
  'newRARecords':6,'newClassification':{'behaviorDefects':4,'testContractRegression':1,'lifecycleRisk':1},'regressionFamilies':3,
  'remainingUniqueFamiliesIncludingGates':{'P0':0,'P1':4,'P2':4,'P3':3},'deduplication':'FA-01 and RA-01 are the same current issue family; do not add twice.'},
 'readiness':{'functional':'NOT READY','performanceStability':'INSUFFICIENT EVIDENCE','platformCoverage':'PARTIAL — Windows/Android; Apple/physical gaps','delegatedGates':'PENDING EVIDENCE','overallStore':'NOT READY'},
 'sourceIntegrity':source,
}
summary['findings']['notFullyClosedIncludingPartialVerification']={'P0':0,'P1':7,'P2':7,'P3':3,'note':'Adds six fixed-partially-verified historical FA records at their historical severity; these are verification gaps, not six additional current reproduced bugs.'}
(OUT/'audit_final_summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf-8')
(OUT/'canonical_current_cases.json').write_text(json.dumps(cases,ensure_ascii=False,indent=2),encoding='utf-8')
(OUT/'android_cases_all.json').write_text(json.dumps(android,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps({'records':len(cases),**counts,'android':len(android),'unchanged':source['unchanged']},indent=2))
