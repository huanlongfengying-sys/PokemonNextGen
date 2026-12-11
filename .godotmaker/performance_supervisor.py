from pathlib import Path
import os,sys,json,time,datetime,subprocess,uuid,hashlib,traceback
P=Path(__file__).resolve().parents[1];G=P/'.godotmaker';R=P/'.codex-maker'
D=Path(r'D:/Godot/AutonomousDev')
sys.dont_write_bytecode=True
sys.path.insert(0,str(D/'ChatMode'))
import chatmaker as qa
sys.path.insert(0,str(G))
from kanto_supervisor import native_inputs
CFG=json.loads((D/'CodexMode/config.json').read_text(encoding='utf8'))
assert CFG['model']=='gpt-6-sol' and CFG['reasoning_effort']=='medium'
assert Path(CFG['project']).resolve()==P.resolve()
ENGINE=Path(qa.CFG['godot']);CODEX=D/'cli/node_modules/.bin/codex.cmd'
assert ENGINE.is_file() and CODEX.is_file()
LOCK=R/'performance_supervisor.lock';STATE=R/'PERFORMANCE_SUPERVISOR_STATE.json';STOP=G/'STOP_PERFORMANCE'
BRIEF=G/'PERFORMANCE_CONTINUOUS.txt'
GATES=[
 ('ordinary10','qa_formal_live_speed_gpu.gd',False,{},'LIVE_GPU_RESULT '),
 ('dense10','qa_perf_high_activity_dec06.gd',False,{},'HIGH_ACTIVITY '),
 ('dense_profile10','qa_perf_restore_speed_dec06.gd',False,{'ECOLOGY_QA_SPEED':'10','ECOLOGY_QA_STRESS':'1','ECOLOGY_QA_ORDERED':'1','ECOLOGY_QA_SECONDS':'30'},'RESTORE_SPEED '),
 ('dense1','qa_perf_restore_speed_dec06.gd',False,{'ECOLOGY_QA_SPEED':'1','ECOLOGY_QA_STRESS':'1','ECOLOGY_QA_ORDERED':'1','ECOLOGY_QA_SECONDS':'20'},'RESTORE_SPEED '),
 ('dense5','qa_perf_restore_speed_dec06.gd',False,{'ECOLOGY_QA_SPEED':'5','ECOLOGY_QA_STRESS':'1','ECOLOGY_QA_ORDERED':'1','ECOLOGY_QA_SECONDS':'20'},'RESTORE_SPEED '),
 ('responsive','qa_perf_responsive_dec06.gd',False,{},'RESPONSIVE_GPU '),
 ('clock','qa_perf_clock_boundary_dec06.gd',True,{},'CLOCK_BOUNDARY '),
 ('exact_walk','qa_perf_walk_publish_dec06.gd',True,{},'WALK_PUBLISH_EXACT '),
 ('mass_battle','qa_formal_mass_battle_dec06.gd',True,{},'MASS_BATTLE_METRICS '),
 ('player','qa_formal_player_polish_dec06.gd',False,{},''),
 ('feedback','qa_formal_player_feedback_dec06.gd',False,{},''),
 ('water','qa_formal_large_water_dec06.gd',True,{},'LARGE_WATER_QA 20/20'),
 ('migration','qa_formal_anchor_migration_save_dec06.gd',True,{},'ANCHOR_MIGRATION_SAVE 12/12')]
def stamp():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def save(stage,**kw):
 state.update(stage=stage,updated_at=stamp(),**kw)
 t=STATE.with_suffix('.tmp');t.write_text(json.dumps(state,ensure_ascii=False,indent=2),encoding='utf8');os.replace(t,STATE)
def stopped():return STOP.exists()
def delay(seconds,stage,**kw):
 save(stage,next_retry_at=(datetime.datetime.now(datetime.timezone.utc)+datetime.timedelta(seconds=seconds)).isoformat(),**kw)
 end=time.monotonic()+seconds
 while time.monotonic()<end and not stopped():time.sleep(min(5,max(0.1,end-time.monotonic())))
def guard(floor):
 while not stopped():
  if qa.mem_kib()>=floor:return True
  delay(30,'waiting_memory',free_kib=qa.mem_kib(),required_kib=floor)
 return False
def hash_file(f):return hashlib.sha256(f.read_bytes()).hexdigest()
def gate_hashes():
 return {name:hash_file(P/'tools'/name) if (P/'tools'/name).is_file() else None for _,name,_,_,_ in GATES}
def gate_drift(pinned,current):
 return {n:{'pinned':h,'current':current.get(n)} for n,h in pinned.items() if current.get(n)!=h}
def quarantined_gate(name,pinned,current,dependencies=None):
 drift=gate_drift(pinned,current)
 relevant={n:row for n,row in drift.items() if n==name or (dependencies is not None and 'tools/'+n in dependencies)}
 return {'pass':False,'stale':True,'quarantined':True,'reason':'Unreviewed independent gate revision; other work continues','changed':relevant} if relevant else None
def worker_status(raw,errors,rc):
 # Only provider error records are authoritative. A tool reading an old
 # quota log or a worker discussing quota must never suspend a success.
 complete=False;provider=[]
 for line in raw.splitlines():
  try:row=json.loads(line)
  except ValueError:continue
  if not isinstance(row,dict):continue
  if row.get('type')=='turn.completed':complete=True
  elif row.get('type') in ('error','turn.failed'):
   provider.append(json.dumps(row,ensure_ascii=False))
 markers=('usage limit','rate limit','quota exceeded','insufficient_quota','rate_limit_exceeded')
 quota=not (rc==0 and complete) and any(x in '\n'.join(provider).lower() for x in markers)
 # CLI startup can fail before emitting JSON. Only explicit provider
 # error lines in stderr are considered, never arbitrary command stdout.
 if not complete and rc!=0 and not provider:
  quota=any(any(x in line.lower() for x in markers) and line.lower().lstrip().startswith(('error:','fatal:','you')) for line in errors.splitlines())
 return complete,quota
# Include the native backend in every independent gate fingerprint.
def gate_inputs(name):
 values=native_inputs(name)
 for f in (P/'runtime/native/ecology_motion').rglob('*'):
  if f.is_file() and f.suffix.lower() in ('.cpp','.h','.hpp','.gdextension','.dll'):
   values[str(f.relative_to(P))]=hash_file(f)
 return values
def production_digest():
 h=hashlib.sha256()
 for f in sorted((P/'runtime').rglob('*')):
  if f.is_file() and f.suffix.lower() in ('.gd','.tscn','.tres','.json','.dll','.gdextension','.cpp','.h','.hpp','.png','.ogg','.wav'):
   h.update(str(f.relative_to(P)).encode());h.update(bytes.fromhex(hash_file(f)))
 h.update((P/'project.godot').read_bytes())
 return h.hexdigest()
def env_for(extra):
 e=os.environ.copy()
 for k in list(e):
  if k.startswith('ECOLOGY_QA_'):e.pop(k)
 e.update(extra);e['GODOT_PATH']=str(ENGINE)
 e['PATH']=str(CODEX.parent)+os.pathsep+str(D/'.venv/Scripts')+os.pathsep+e.get('PATH','')
 return e
def execute(folder,label,args,env,timeout,stdin=None,hidden=True):
 log=folder/(label+'.log');err=folder/(label+'.stderr')
 with log.open('wb') as out,err.open('wb') as er:
  ch=subprocess.Popen(args,cwd=P,env=env,stdin=stdin,stdout=out,stderr=er,creationflags=subprocess.CREATE_NO_WINDOW if hidden else 0)
  save(state['stage'],child_pid=ch.pid,active_log=str(log))
  try:rc=ch.wait(timeout=timeout)
  except subprocess.TimeoutExpired:
   subprocess.run(['taskkill.exe','/PID',str(ch.pid),'/T','/F'],capture_output=True,timeout=30)
   rc=ch.wait(timeout=30)
   return rc,log,err,True
 return rc,log,err,False
def run_gate(folder,spec):
 label,name,headless,env,marker=spec
 if not guard(2621440):return {'pass':False,'stopped':True}
 save('independent_acceptance',gate=label,run_folder=str(folder))
 before=gate_inputs(name)
 args=[str(ENGINE)]+(['--headless'] if headless else ['--resolution','1000x700'])+['--path',str(P),'--log-file',str(folder/(label+'.engine.log')),'--script','res://tools/'+name]
 rc,log,err,timeout=execute(folder,label,args,env_for(env),240,hidden=headless)
 raw=log.read_text(encoding='utf8',errors='replace')+'\n'+err.read_text(encoding='utf8',errors='replace')
 after=gate_inputs(name)
 changed=sorted(k for k in before.keys()|after.keys() if before.get(k)!=after.get(k))
 result={'pass':rc==0 and not timeout and not changed and (not marker or marker in raw) and not any(x in raw for x in ['SCRIPT ERROR','Parse Error:','\nFAIL ']),'exit':rc,'log':str(log),'stale':bool(changed),'changed':changed[:30]}
 if label in ('ordinary10','dense10','dense_profile10','dense1','dense5','responsive') and not any(l.startswith(marker+'{') for l in raw.splitlines()):
  result['pass']=False;result['missing_speed_metrics']=True
 if label in ('ordinary10','dense10','dense_profile10','dense1','dense5','responsive') and any(l.startswith(marker+'{') for l in raw.splitlines()):
  line=next(l for l in reversed(raw.splitlines()) if l.startswith(marker+'{'))
  m=json.loads(line[len(marker):]);result['metrics']=m
  actual=m.get('actual',0);target=float(env.get('ECOLOGY_QA_SPEED','10'))
  required={1:.98,5:4.95,10:9.8}[target]
  debt=m.get('debt',m.get('debt_seconds',9999))
  windows=m.get('five_second_rates',[])
  extra=actual>=required and m.get('p95_ms',9999)<=16.7 and m.get('p99_ms',9999)<=33.3 and m.get('over100',-1)==0 and m.get('over500',-1)==0 and debt<=1.0
  if 'min_two_second_rate' in m:extra=extra and m['min_two_second_rate']>=9.5
  if windows:extra=extra and min(windows)>=target*.95
  if label.startswith('dense'):extra=extra and m.get('population')==296 and m.get('max_motors',0)>=100
  if label=='responsive':extra=extra and m.get('population')==296
  result['pass']=result['pass'] and extra
 return result
def work(folder,feedback):
 if not guard(1048576):return {'stopped':True}
 # Honor existing live worker locks. Never remove a foreign lock.
 while not stopped() and any((R/x).exists() for x in ['run.lock','kanto_worker.lock']):
  delay(30,'waiting_worker_lock')
 if stopped():return {'stopped':True}
 brief=folder/'brief.txt'
 brief.write_text(BRIEF.read_text(encoding='utf8')+'\nIndependent gate scripts (do not edit): '+', '.join(x[1] for x in GATES)+'\nPrior evidence: '+json.dumps(feedback,ensure_ascii=False)[-40000:]+'\nWrite actual report in '+str(folder)+'; read latest source and logs; fix highest impact bottleneck, do not repeat stale baseline needlessly.\n',encoding='utf8')
 args=[str(CODEX),'exec','--model',CFG['model'],'-c','model_reasoning_effort=medium','-c','windows.sandbox="unelevated"','--sandbox','workspace-write','--skip-git-repo-check','--json','-o',str(folder/'last_message.txt'),'-']
 save('worker_running',run_folder=str(folder))
 with brief.open('rb') as inp:rc,log,err,timed=execute(folder,'worker',args,env_for({}),3600,stdin=inp)
 raw=log.read_text(encoding='utf8',errors='replace');errors=err.read_text(encoding='utf8',errors='replace')
 complete,quota=worker_status(raw,errors,rc)
 return {'exit':rc,'complete':complete,'timeout':timed,'quota':quota,'log':str(log),'stderr':str(err)}
def main():
 global state
 fd=os.open(LOCK,os.O_CREAT|os.O_EXCL|os.O_WRONLY);os.write(fd,str(os.getpid()).encode());os.close(fd)
 try:
  pinned=gate_hashes()
  if STATE.exists():
   previous=json.loads(STATE.read_text(encoding='utf8'))
   if previous.get('stage')!='stopped':raise RuntimeError('Resume requires a gracefully stopped controller')
   run=Path(previous['run_root']);assert run.is_dir()
   state=previous
   prior_pins=state.get('gate_hashes',{})
   approved={'qa_formal_large_water_dec06.gd':('c9b51d051e12a1cc9103774dc7393e6b988e4cb29a8d115801821bbba0eea7d9','7eae0e3f5ad6d8303a0cbe7e49241f79a51825df6678bc07e0511e6311937436')}
   for name,previous_hash in prior_pins.items():
    if (previous_hash,pinned.get(name))!=approved.get(name):pinned[name]=previous_hash
   state.update(pid=os.getpid(),resumed_at=stamp(),gate_hashes=pinned,consecutive_passes=0,architecture_revision='dec07-resilient',child_pid=None)
   prior=state.get('last_worker',{})
   if prior.get('quota') and prior.get('exit')==0 and prior.get('complete'):
    state['history'].append({'correction':'Successful prior worker was misclassified by legacy substring detector','cycle':state['attempt'],'original':dict(prior)})
    state['last_worker']=dict(prior,quota=False)

  else:
   run=R/('performance-continuous-'+datetime.datetime.now().strftime('%Y%m%d-%H%M%S')+'-'+uuid.uuid4().hex[:6]);run.mkdir()
   state={'pid':os.getpid(),'started_at':stamp(),'run_root':str(run),'model':CFG['model'],'effort':CFG['reasoning_effort'],'attempt':0,'continuous':True,'gate_hashes':pinned,'stop_file':str(STOP),'history':[],'consecutive_passes':0,'architecture_revision':'dec07'}
  save('starting')
  feedback={'baseline_reports':['runtime/ecology/PERFORMANCE_CURRENT_DENSITY_DEC06.md','runtime/ecology/PERFORMANCE_CORE_REBUILD_DEC06.md','runtime/ecology/PERFORMANCE_RESTORE_SPEED_DEC06.md','runtime/ecology/PERFORMANCE_ARCHITECTURE_DEC07.md'],'gates':state.get('latest_gates',{}),'remaining':'Native architecture: finish packed batch motor, event ownership, and independent whole-scene gates. Previous gate results predate architecture revision.'}
  retry=0;need_worker=True;last_accepted_digest=None
  if state.get('last_worker',{}).get('quota'):
   # Never re-date a historical provider clock-only message on restart.
   # Keep the absolute persisted backoff, unless the owner explicitly
   # requests one normal fresh attempt after reporting restored access.
   if '--retry-now' in sys.argv[1:]:
    state['history'].append({'cycle':state['attempt'],'owner_retry_requested_at':stamp(),'previous_retry_at':state.get('next_retry_at'),'reason':'One ordinary provider attempt; fresh quota response retains normal backoff'})
    save('starting',next_retry_at=None,reason='Owner requested a fresh provider attempt')
   else:
    until=state.get('next_retry_at')
    if until:
     deadline=datetime.datetime.fromisoformat(until)
     remaining=(deadline-datetime.datetime.now(datetime.timezone.utc)).total_seconds()
     if remaining>0:delay(remaining,'waiting_quota',reason='Persisted absolute retry time; architecture task queued')
  while not stopped():
   try:
    drift=gate_drift(pinned,gate_hashes())
    save('cycle_preflight',gate_review_pending=drift,reason='Quarantined gates remain unaccepted; independent construction continues' if drift else '')
    state['attempt']+=1
    folder=run/('cycle-%04d'%state['attempt']);folder.mkdir()
    if need_worker:
     before_worker=production_digest()
     w=work(folder,feedback)
     state['history'].append({'cycle':state['attempt'],'worker':w,'folder':str(folder)})
     save('worker_returned',last_worker=w)
     if stopped():break
     if w.get('quota'):
      retry+=1;delay(min(3600,900*2**min(retry-1,2)),'waiting_quota',last_worker=w);continue
     if w.get('exit')!=0 or not w.get('complete'):
      retry+=1;delay(min(1800,60*2**min(retry,5)),'waiting_worker_retry',last_worker=w);continue
     retry=0
     after_worker=production_digest()
     if before_worker==after_worker and last_accepted_digest==after_worker and state.get('latest_gates'):
      state['history'].append({'cycle':state['attempt'],'unchanged_production':True,'folder':str(folder)})
      feedback={'gates':state['latest_gates'],'remaining':'No production change retained. Continue next architectural milestone; no repeated tiny cache trials.'}
      save('unchanged_production',last_worker=w)
      delay(20,'next_architecture_cycle');continue
    results={}
    suite_before=production_digest()
    for spec in GATES:
     if stopped():break
     label,name=spec[:2]
     current=gate_hashes()
     blocked=quarantined_gate(name,pinned,current,gate_inputs(name))
     result=blocked if blocked is not None else run_gate(folder,spec)
     # A revision during a test cannot be accepted either.
     blocked=quarantined_gate(name,pinned,gate_hashes(),gate_inputs(name))
     if blocked is not None:result=dict(result,**blocked)
     results[label]=result
     save('independent_acceptance',latest_gates=results,gate_review_pending=gate_drift(pinned,gate_hashes()))
    suite_stable=suite_before==production_digest()
    if stopped():break
    all_pass=suite_stable and len(results)==len(GATES) and all(v['pass'] for v in results.values()) and gate_hashes()==pinned
    if suite_stable and len(results)==len(GATES) and not any(v.get('stale') for v in results.values()):last_accepted_digest=suite_before
    state['history'].append({'cycle':state['attempt'],'gates':results,'all_pass':all_pass,'folder':str(folder)})
    feedback={'gates':results,'all_pass':all_pass,'suite_stable':suite_stable,'gate_review_pending':gate_drift(pinned,gate_hashes())}
    if all_pass:
     state['consecutive_passes']+=1;need_worker=False
     if state['consecutive_passes']>=2:delay(1800,'monitoring_passed',latest_gates=results)
     else:save('confirming_full_pass')
    else:
     state['consecutive_passes']=0
     need_worker=any(not v.get('pass') and not v.get('stale') for v in results.values())
     if not need_worker and any(v.get('quarantined') for v in results.values()):
      delay(60,'review_pending_monitoring',latest_gates=results,reason='All other current checks passed or stale; no global completion');continue
     delay(15,'retry_after_acceptance',latest_gates=results)
   except Exception as e:
    retry+=1;delay(min(1800,60*2**min(retry,4)),'waiting_recoverable_error',error=str(e),trace=traceback.format_exc()[-4000:])
  save('stopped')
 finally:LOCK.unlink(missing_ok=True)
if __name__=='__main__':main()
