"""One-shot upgrade at the existing supervisor's idle boundary."""
from pathlib import Path
import os,sys,subprocess,time,json,datetime
P=Path(__file__).resolve().parents[1];R=P/'.codex-maker'
STATE=R/'KANTO_SUPERVISOR_STATE.json';LOCK=R/'kanto_supervisor.lock'
OLD=int(sys.argv[1]);BACKUP=Path(sys.argv[2]);LOG=BACKUP/'handoff_status.json'
def emit(stage,**kw):
 value={'stage':stage,'old_pid':OLD,'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),**kw}
 tmp=LOG.with_suffix('.tmp');tmp.write_text(json.dumps(value,indent=2),encoding='utf8');os.replace(tmp,LOG)
def process(pid):
 command="Get-CimInstance Win32_Process -Filter 'ProcessId="+str(pid)+"' | Select-Object ProcessId,CommandLine | ConvertTo-Json -Compress"
 q=subprocess.run(['powershell.exe','-NoProfile','-Command',command],capture_output=True,text=True,encoding='utf8',errors='replace',timeout=12)
 if q.returncode:raise RuntimeError('process inventory failed')
 return json.loads(q.stdout) if q.stdout.strip() else None
def read():return json.loads(STATE.read_text(encoding='utf8'))
emit('waiting_for_idle_boundary')
while True:
 s=read()
 if s.get('pid')!=OLD:
  emit('owner_changed_no_action',current_pid=s.get('pid'));break
 if s.get('stage') in ('priority_self_acceptance_passed','priority_native_gates_passed_review_required'):
  emit('old_controller_completed_no_action');break
 if not LOCK.is_file() or LOCK.read_text().strip()!=str(OLD):
  emit('lock_changed_no_action');break
 if s.get('stage') not in ('waiting_resource','waiting_retry') or (R/'run.lock').exists():
  time.sleep(1);continue
 # The old controller sleeps at least 15 seconds after publishing these
 # states. Only act in the first few seconds, not near the wakeup.
 age=(datetime.datetime.now(datetime.timezone.utc)-datetime.datetime.fromisoformat(s['updated_at'])).total_seconds()
 if age<0 or age>4:
  time.sleep(0.5);continue
 prior=process(OLD)
 if not prior or 'kanto_supervisor.py' not in prior.get('CommandLine',''):
  emit('identity_not_verified_no_action');break
 newer=read()
 if newer.get('updated_at')!=s.get('updated_at') or newer.get('stage')!=s.get('stage') or (R/'run.lock').exists() or LOCK.read_text().strip()!=str(OLD):continue
 age=(datetime.datetime.now(datetime.timezone.utc)-datetime.datetime.fromisoformat(s['updated_at'])).total_seconds()
 if age>6:continue
 # Stop only the proven idle controller, not its process tree or any
 # Godot instance. Existing completed work/state remains on disk.
 q=subprocess.run(['taskkill.exe','/PID',str(OLD),'/F'],capture_output=True,text=True,timeout=10)
 if q.returncode:
  emit('handoff_stop_failed',returncode=q.returncode);break
 for _ in range(20):
  if process(OLD) is None:break
  time.sleep(0.2)
 else:
  emit('old_controller_still_alive');break
 if (R/'run.lock').exists() or not LOCK.is_file() or LOCK.read_text().strip()!=str(OLD):
  emit('lock_changed_after_stop_no_action');break
 os.replace(LOCK,BACKUP/'retired_controller.lock')
 (BACKUP/'state_at_handoff.json').write_text(json.dumps(read(),ensure_ascii=True,indent=2),encoding='utf8')
 with (BACKUP/'new_controller.stdout').open('ab') as out:
  child=subprocess.Popen([sys.executable,str(P/'.godotmaker/kanto_supervisor.py'),'--resume'],cwd=P,stdout=out,stderr=subprocess.STDOUT,creationflags=subprocess.CREATE_NO_WINDOW)
 emit('new_controller_launched',launcher_pid=child.pid)
 break
