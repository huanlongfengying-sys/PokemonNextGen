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
 ('water','qa_formal_large_water_dec06.gd',True,{},'LARGE_WATER_QA 12/12'),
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
def gate_hashes():return {name:hash_file(P/'tools'/name) for _,name,_,_,_ in GATES}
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
 before=native_inputs(name)
 args=[str(ENGINE)]+(['--headless'] if headless else ['--resolution','1000x700'])+['--path',str(P),'--log-file',str(folder/(label+'.engine.log')),'--script','res://tools/'+name]
 rc,log,err,timeout=execute(folder,label,args,env_for(env),240,hidden=headless)
 raw=log.read_text(encoding='utf8',errors='replace')+'\n'+err.read_text(encoding='utf8',errors='replace')
 after=native_inputs(name)
 changed=sorted(k for k in before.keys()|after.keys() if before.get(k)!=after.get(k))
 result={'pass':rc==0 and not timeout and not changed and (not marker or marker in raw) and not any(x in raw for x in ['SCRIPT ERROR','Parse Error:','\nFAIL ']),'exit':rc,'log':str(log),'stale':bool(changed),'changed':changed[:30]}
 if marker.endswith(' ') and any(l.startswith(marker+'{') for l in raw.splitlines()):
  line=next(l for l in reversed(raw.splitlines()) if l.startswith(marker+'{'))
  m=json.loads(line[len(marker):]);result['metrics']=m
  actual=m.get('actual',0);target=float(env.get('ECOLOGY_QA_SPEED','10'))
  required={1:.98,5:4.95,10:9.8}[target]
  debt=m.get('debt',m.get('debt_seconds',9999))
  windows=m.get('five_second_rates',[])
  extra=actual>=required and m.get('p95_ms',9999)<=16.7 and m.get('p99_ms',0)<=33.3 and m.get('over100',0)==0 and m.get('over500',0)==0 and debt<=1.0
  if 'min_two_second_rate' in m:extra=extra and m['min_two_second_rate']>=9.5
  if windows:extra=extra and min(windows)>=target*.95
  if label.startswith('dense'):extra=extra and m.get('population')==296 and m.get('max_motors',0)>=100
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
 complete=False
 for line in raw.splitlines():
  try:complete=complete or json.loads(line).get('type')=='turn.completed'
  except ValueError:pass
 return {'exit':rc,'complete':complete,'timeout':timed,'quota':any(x in (raw+errors).lower() for x in ['usage limit','rate limit','quota exceeded','insufficient_quota']),'log':str(log),'stderr':str(err)}
def main():
 global state
 fd=os.open(LOCK,os.O_CREAT|os.O_EXCL|os.O_WRONLY);os.write(fd,str(os.getpid()).encode());os.close(fd)
 try:
  run=R/('performance-continuous-'+datetime.datetime.now().strftime('%Y%m%d-%H%M%S')+'-'+uuid.uuid4().hex[:6]);run.mkdir()
  pinned=gate_hashes()
  state={'pid':os.getpid(),'started_at':stamp(),'run_root':str(run),'model':CFG['model'],'effort':CFG['reasoning_effort'],'attempt':0,'continuous':True,'gate_hashes':pinned,'stop_file':str(STOP),'history':[],'consecutive_passes':0}
  save('starting')
  feedback={'baseline_reports':['runtime/ecology/PERFORMANCE_CURRENT_DENSITY_DEC06.md','runtime/ecology/PERFORMANCE_CORE_REBUILD_DEC06.md','runtime/ecology/PERFORMANCE_RESTORE_SPEED_DEC06.md'],'remaining':'current 74 and dense 296 must be measured again; optimize everything players experience'}
  retry=0;need_worker=True
  while not stopped():
   try:
    if gate_hashes()!=pinned:
     delay(60,'gate_integrity_review',reason='Independent gate source changed; manual review required. No acceptance.');continue
    state['attempt']+=1
    folder=run/('cycle-%04d'%state['attempt']);folder.mkdir()
    if need_worker:
     w=work(folder,feedback)
     state['history'].append({'cycle':state['attempt'],'worker':w,'folder':str(folder)})
     save('worker_returned',last_worker=w)
     if stopped():break
     if w.get('quota'):
      retry+=1;delay(min(3600,900*2**min(retry-1,2)),'waiting_quota',last_worker=w);continue
     if w.get('exit')!=0 or not w.get('complete'):
      retry+=1;delay(min(1800,60*2**min(retry,5)),'waiting_worker_retry',last_worker=w);continue
     retry=0
    results={}
    for spec in GATES:
     if stopped():break
     result=run_gate(folder,spec);results[spec[0]]=result
     save('independent_acceptance',latest_gates=results)
     if gate_hashes()!=pinned:break
    if stopped():break
    all_pass=len(results)==len(GATES) and all(v['pass'] for v in results.values()) and gate_hashes()==pinned
    state['history'].append({'cycle':state['attempt'],'gates':results,'all_pass':all_pass,'folder':str(folder)})
    feedback={'gates':results,'all_pass':all_pass}
    if all_pass:
     state['consecutive_passes']+=1;need_worker=False
     if state['consecutive_passes']>=2:delay(1800,'monitoring_passed',latest_gates=results)
     else:save('confirming_full_pass')
    else:
     state['consecutive_passes']=0
     need_worker=any(not v.get('pass') and not v.get('stale') for v in results.values())
     delay(15,'retry_after_acceptance',latest_gates=results)
   except Exception as e:
    retry+=1;delay(min(1800,60*2**min(retry,4)),'waiting_recoverable_error',error=str(e),trace=traceback.format_exc()[-4000:])
  save('stopped')
 finally:LOCK.unlink(missing_ok=True)
if __name__=='__main__':main()
