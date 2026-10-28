import json
from pathlib import Path
import subprocess
import time

OUT=Path(__file__).resolve().parent
SERIAL='emulator-5556'
def adb(*args):
    return subprocess.run(['adb','-s',SERIAL,*args],capture_output=True,text=True,timeout=25)
def focus():
    text=adb('shell','dumpsys','window').stdout
    return '\n'.join(x for x in text.splitlines() if 'mCurrentFocus=' in x)

seen=[]
deadline=time.monotonic()+300
while len(seen)<2 and time.monotonic()<deadline:
    current=focus()
    if 'com.android.printspooler' not in current:
        time.sleep(1);continue
    number=len(seen)+1
    record={'visit':number,'focus':current,'observedEpoch':time.time()}
    for attempt in range(12):
        adb('shell','uiautomator','dump',f'/sdcard/reaudit-print-{number}.xml')
        adb('pull',f'/sdcard/reaudit-print-{number}.xml',str(OUT/f'android_print_{number}.xml'))
        xml=(OUT/f'android_print_{number}.xml').read_text(encoding='utf-8')
        record['xmlAttempts']=attempt+1
        record['hasLoadingText']='Loading' in xml or 'Preparing' in xml
        if not record['hasLoadingText']:break
        time.sleep(1)
    adb('shell','screencap','-p',f'/sdcard/reaudit-print-{number}.png')
    adb('pull',f'/sdcard/reaudit-print-{number}.png',str(OUT/f'android_print_{number}.png'))
    record['captureEpoch']=time.time()
    record['physicalPrintSubmitted']=False
    record['backIssued']=adb('shell','input','keyevent','4').returncode==0
    seen.append(record)
    (OUT/'android_print_observer.json').write_text(json.dumps({'visits':seen},indent=2),encoding='utf-8')
    for _ in range(20):
        if 'com.android.printspooler' not in focus():break
        time.sleep(.25)
    time.sleep(.5)
print(json.dumps({'visits':seen,'completed':len(seen)==2},indent=2))
if len(seen)!=2:raise SystemExit(1)
