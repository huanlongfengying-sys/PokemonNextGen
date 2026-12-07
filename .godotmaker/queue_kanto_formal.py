from pathlib import Path
import json, os, subprocess, time, datetime, sys
P=Path(r'D:/PKSA-final/PokemonNextGen'); G=P/'.godotmaker'; R=P/'.codex-maker'
prior=R/'20261205T225438Z-kanto-stage-c-159920/run.json'
status=R/'KANTO_FORMAL_QUEUE.json'
lock=R/'kanto_formal_queue.lock'
fd=os.open(lock,os.O_CREAT|os.O_EXCL|os.O_WRONLY)
with os.fdopen(fd,'w') as f:f.write(str(os.getpid()))
record={'pid':os.getpid(),'prior':str(prior),'task':'mandatory formal release','stage':'waiting_for_existing_run','created_at':datetime.datetime.now(datetime.timezone.utc).isoformat()}
def save():
 t=status.with_suffix('.tmp');t.write_text(json.dumps(record,indent=2),encoding='utf8');os.replace(t,status)
try:
 save();print('FORMAL_QUEUE_ACTIVE',os.getpid(),flush=True)
 deadline=time.monotonic()+8*3600
 while time.monotonic()<deadline:
  a=json.loads(prior.read_text(encoding='utf8'))
  if a.get('ended_at') and a.get('stage') not in ['launching','running'] and not (R/'run.lock').exists():
   break
  time.sleep(10)
 else:
  record['stage']='blocked_prior_run_timeout';save();sys.exit(2)
 record['prior_stage']=a['stage']
 for l in [P/'.chatmaker/run.lock',G/'run.lock',R/'run.lock']:
  if l.exists():
   record['stage']='blocked_competing_lock';record['lock']=str(l);save();sys.exit(2)
 record['stage']='launching_formal';save()
 child=subprocess.Popen([sys.executable,str(G/'run_kanto_formal.py')],cwd=P)
 record['stage']='formal_runner_started';record['child_pid']=child.pid;save()
 print('FORMAL_RUNNER_STARTED',child.pid,flush=True)
 rc=child.wait()
 record['stage']='formal_runner_exited';record['exit_code']=rc;save();sys.exit(rc)
finally:lock.unlink(missing_ok=True)
