from pathlib import Path
import os, sys, json, datetime, hashlib, subprocess, uuid
sys.dont_write_bytecode=True
P=Path(r'D:/PKSA-final/PokemonNextGen')
D=Path(r'D:/Godot/AutonomousDev')
sys.path.insert(0,str(D/'ChatMode'))
import chatmaker as qa
cfg=json.loads((D/'CodexMode/config.json').read_text(encoding='utf8'))
assert cfg['model']=='gpt-6-sol' and cfg['reasoning_effort']=='medium'
assert cfg['project'].replace('\\','/').lower()==str(P).replace('\\','/').lower()
assert (P/'project.godot').is_file()
assert qa.mem_kib()>=716800, 'below 700 MiB available'
for lock in [P/'.chatmaker/run.lock', P/'.godotmaker/run.lock']:
    if lock.exists(): raise RuntimeError('Existing run lock: '+str(lock))
runs=P/'.codex-maker';runs.mkdir(exist_ok=True)
lock=runs/'run.lock'
fd=os.open(lock,os.O_CREAT|os.O_EXCL|os.O_WRONLY)
with os.fdopen(fd,'w') as h:h.write(str(os.getpid()))
try:
    folder=runs/(datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'-kanto-stage-c-'+uuid.uuid4().hex[:6]);folder.mkdir()
    env=os.environ.copy()
    env['PATH']=str(D/'cli/node_modules/.bin')+os.pathsep+str(D/'.venv/Scripts')+os.pathsep+env.get('PATH','')
    env['GODOT_PATH']=qa.CFG['godot']
    codex=D/'cli/node_modules/.bin/codex.cmd'
    assert codex.is_file()
    args=[str(codex),'exec','--model',cfg['model'],'-c','model_reasoning_effort=medium','-c','windows.sandbox="unelevated"','--sandbox','workspace-write','--skip-git-repo-check','--json','-o',str(folder/'last_message.txt'),'-']
    brief=P/'.godotmaker/KANTO_STAGE_C.txt'
    record={'mode':'existing GodotMaker scoped Codex adapter','task':'NG-KANTO Stage C/D all 151 capability profiles and family ecology','model':cfg['model'],'reasoning_effort':cfg['reasoning_effort'],'pid':os.getpid(),'started_at':qa.utc(),'stage':'launching','windows_sandbox':'unelevated','memory_kib':qa.mem_kib(),'brief_sha256':hashlib.sha256(brief.read_bytes()).hexdigest(),'args':args}
    result=folder/'run.json'
    def save():
        tmp=result.with_suffix('.tmp');tmp.write_text(json.dumps(record,indent=2),encoding='utf8');os.replace(tmp,result)
    save();print('CODEX_RUN',folder,flush=True)
    with brief.open('rb') as inp,(folder/'events.jsonl').open('wb') as out,(folder/'stderr.log').open('wb') as err:
        proc=subprocess.Popen(args,cwd=P,env=env,stdin=inp,stdout=out,stderr=err)
        record['agent_pid']=proc.pid;record['stage']='running';save()
        print('AGENT_PID',proc.pid,flush=True)
        rc=proc.wait()
    record['exit_code']=rc;record['ended_at']=qa.utc();record['stage']='agent_exited'
    events=[]
    for line in (folder/'events.jsonl').read_text(encoding='utf8',errors='replace').splitlines():
        try:events.append(json.loads(line).get('type'))
        except ValueError:pass
    record['stage']='independent_review_pending' if rc==0 and 'turn.completed' in events and 'turn.failed' not in events else 'blocked_or_incomplete'
    errors=(folder/'stderr.log').read_text(encoding='utf8',errors='replace')
    if 'setup helper exited' in errors: record['stage']='blocked_sandbox_setup'
    save();print('AGENT_EXIT',rc,record['stage'],flush=True);sys.exit(rc if rc else (0 if record['stage']=='independent_review_pending' else 2))
finally:
    lock.unlink(missing_ok=True)
