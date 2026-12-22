"""Record the real simulator screen between two UI-test markers. Run on a fresh simulator."""
import os, signal, subprocess, sys
from pathlib import Path
from time import monotonic

os.chdir(Path(__file__).resolve().parents[1])
device, folder, name = sys.argv[1:]
root = Path('.build')
root.mkdir(exist_ok=True)
log, video = root/(name+'.log'), root/(name+'.mov')
if log.exists() or video.exists(): raise SystemExit('Choose an unused run name')
task = ['xcodebuild','-project','iFruit.xcodeproj','-scheme','iFruit','-configuration','Debug',
        '-sdk','iphonesimulator','-destination',f'id={device},arch=arm64',
        '-derivedDataPath',str(root/folder),'-parallel-testing-enabled','NO',
        '-only-testing:iFruitUITests/HandsetTests/testZWalkthrough',
        'SWIFT_TREAT_WARNINGS_AS_ERRORS=YES','test']
recorder = None
elapsed = None
with log.open('w') as stream, subprocess.Popen(task,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,bufsize=1) as test:
    try:
        for event in test.stdout:
            stream.write(event)
            if 'Test Case ' in event or 'error: ' in event: print(event.strip()[:450],flush=True)
            if 'iFruitVideoBegin' in event and recorder is None:
                start = monotonic()
                recorder = subprocess.Popen(['xcrun','simctl','io',device,'recordVideo','--codec=h264','--mask=ignored',str(video)])
            if 'iFruitVideoEnd' in event and recorder is not None and elapsed is None:
                elapsed = monotonic()-start
                recorder.send_signal(signal.SIGINT)
                recorder.wait(timeout=30)
        result = test.wait()
    finally:
        if recorder is not None and recorder.poll() is None:
            recorder.send_signal(signal.SIGINT)
            recorder.wait(timeout=30)
if result or elapsed is None or elapsed < 20: raise SystemExit('Review '+str(log))
print(f'Recorded {elapsed:.2f} seconds')
# The simulator only emits changing frames. Restore the final desktop hold.
subprocess.run(['ffmpeg','-nostdin','-v','error','-y','-i',str(video),'-vf',
                'fps=30,scale=900:-2:flags=lanczos,setsar=1,tpad=stop_mode=clone:stop_duration=1.6',
                '-an','-c:v','libx264','-preset','fast',
                '-crf','17','-pix_fmt','yuv420p','-movflags','+faststart',str(root/(name+'.mp4'))],check=True)
