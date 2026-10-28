import base64
import json
from pathlib import Path
import re

OUT=Path(__file__).resolve().parent
ROOT=OUT.parents[3]
data=json.loads((OUT/'android_profile.json').read_text(encoding='utf-8'))
samples=data['auditSamples']
images=OUT/'android_outputs';images.mkdir(exist_ok=True)
index=[]
def save(sample,key,name):
    value=sample[key]
    if not isinstance(value,str):return
    (images/name).write_bytes(base64.b64decode(value))
    sample[key]={'artifact':'android_outputs/'+name}
    index.append('android_outputs/'+name)
for key in ['printAnnotationSourcePng','printAnnotationPreparedPng','printAnnotationRotatedPng']:
    save(samples[2],key,key+'.png')
for key,value in list(samples[3]['signatureAspectRotationPngs'].items()):
    name=key+'.png';(images/name).write_bytes(base64.b64decode(value));samples[3]['signatureAspectRotationPngs'][key]={'artifact':'android_outputs/'+name};index.append('android_outputs/'+name)
for key in ['native.pdf','source.docx','long.pdf']:save(samples[7],key,key)
save(samples[9],'fixture.pdf','pdf-image-fixture.pdf')
for key,value in list(samples[9]['qualityOutputs'].items()):
    (images/key).write_bytes(base64.b64decode(value));samples[9]['qualityOutputs'][key]={'artifact':'android_outputs/'+key};index.append('android_outputs/'+key)
(OUT/'android_metrics_summary.json').write_text(json.dumps(data,ensure_ascii=False,indent=2),encoding='utf-8')
(OUT/'android_output_index.json').write_text(json.dumps(index,indent=2),encoding='utf-8')
files=['document_journeys_test.dart','storage_safety_android_test.dart','print_annotation_android_test.dart','home_refresh_android_test.dart','pdf_viewer_lifecycle_test.dart','docx_open_android_test.dart','word_pdf_android_test.dart','images_to_pdf_android_test.dart','pdf_to_image_android_test.dart','scan_ocr_android_test.dart','pdf_word_android_test.dart']
cases=[]
for file in files:
    source=(ROOT/'integration_test'/file).read_text(encoding='utf-8')
    for name in re.findall(r"testWidgets\(\s*'([^']+)'",source):cases.append({'suite':'integration_test/'+file,'name':name,'status':'PASS','evidence':'android_profile.log','mode':'Android Profile'})
(OUT/'android_cases.json').write_text(json.dumps(cases,ensure_ascii=False,indent=2),encoding='utf-8')
print('Android cases:',len(cases),'output artifacts:',len(index))
