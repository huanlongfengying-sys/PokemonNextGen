from pathlib import Path
import os,sys,json,time,datetime,hashlib,subprocess,uuid
P=Path(r'D:/PKSA-final/PokemonNextGen');D=Path(r'D:/Godot/AutonomousDev');G=P/'.godotmaker';R=P/'.codex-maker'
sys.dont_write_bytecode=True;sys.path.insert(0,str(D/'ChatMode'))
import chatmaker as qa
CFG=json.loads((D/'CodexMode/config.json').read_text(encoding='utf8'))
assert CFG['model']=='gpt-6-sol' and CFG['reasoning_effort']=='medium'
assert CFG['project'].replace('\\','/').lower()==str(P).lower().replace('\\','/')
ENGINE=Path(qa.CFG['godot']); assert ENGINE.is_file()
PACKAGES=[{"key": "food_resource_cycle", "qa": "qa_kanto_food_resource_cycle_live.gd", "marker": "KANTO_FOOD_RESOURCE_CYCLE_LIVE_OK", "task": "Complete all 146 active original Kanto species food and resource cycles on current formal v3 384x288, 74 ordinary families x4=296 founders, five retired legends. Per-species audit actual edible resources, physiology/body/medium, source owners, reachable ingestion; larva/pupa reserves, aquatic/cave, herbivore/seed/nectar/fruit/roots, predator/omnivore/carrion, mineral/electrical/special energy needs grounded in native data. Close all unsupported food sources, finite production/regeneration, actual movement/contact/debit/satiation, waste/decomposition/soil nutrient reuse, finite resource and mass conservation. Reuse current meat/soil/environment/material/water/skill/body/UID/clock/save/food ledger. Real paid hunting hits/KO/death and meat, real prey selection, scavenging before hunting when appropriate, preserve active G search, raids/home ranges/needs recovery. No teleport, fabricated receipt, free resource, forced feeding, or second ledger. Read local RimWorld architecture reference JobGiver_GetFood, FoodUtility, PredatorHunt, reservation/region/TickManager patterns; do not copy proprietary source wholesale. Local source and existing assets first, mature compatible Git implementations before rewriting. Actual current source not stale reports. Per-species coverage matrix and strict tests for all food mechanisms, depletion/regeneration, legal negative cases, resource/soil/waste conservation with save/reload, real visible feeding, natural mixed 296-founder long-run with food/death/stock/performance evidence. Do not claim balanced on forced fixtures. Bounded local queries and preserve 1/5/10x speed. Existing formal entry only, no v3 save reset. Retain prior breeding/evolution work and defer unresolved unrelated tasks."}, {"key": "universal_animation_behavior", "qa": "qa_kanto_universal_animation_live.gd", "marker": "KANTO_UNIVERSAL_ANIMATION_LIVE_OK", "task": "Complete common animation and visible behavior for all 146 active Kanto species and all nine body types (worm/fixed/winged/bird/biped/quadruped/serpent/aquatic/floating). Reuse actual animator, presentation scene, normal/shiny/cry sheets, 90 existing clips and shared primitives. Inherit at least 79 required actions and 36 naturally occurring leisure modes. Cover all actual food/water resource contact, rest/sleep/groom, wound/KO/death, growth/evolution, courtship/egg/hatch/care, ground/air/water/dig/climb/land, society/tribe/territory/raid/G search, paid battle operations and leisure. Actual physical contact and movement determine animation; recognizable without text, correct direction, pivots, scale, held props, contact, sound, suitable particles but never particles alone or identical bobbing. Local matching assets first, mature compatible Git source and free online asset packs second, AI assets if necessary; no crude handmade placeholder. Record source/license/hashes, no unclear redistribution. Reuse existing animation and behavior owner, no parallel state machine. Read local RimWorld job/toil and Godot source donors. Per-body/per-action matrix, actual formal scene native and GPU continuous samples with real receipts, dynamic no-text inspection at normal zoom, action timing, audio, death and meat; no fake screenshots, no headless-only visual completion, distinguish technical evidence from independent visual acceptance. Preserve v3 formal 384x288/296 founders, active saves, 1/5/10 speed, food/physics/combat, performance. Culling/pooling/cached geometry, no full-world per-frame art sync. No unrelated work."}]
# JSON package entries contain only strings. No automated success on turn completion.
MAX_TOTAL=None; MAX_ATTEMPTS=None
LOCK=R/'kanto_supervisor.lock'; RUNLOCK=R/'kanto_worker.lock'
STATE=R/'KANTO_SUPERVISOR_STATE.json'
GATE=P/'tools/qa_kanto_formal_v3.gd'
def stamp():return datetime.datetime.now(datetime.timezone.utc).isoformat()
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def atomic(p,obj):
 t=p.with_suffix('.tmp');t.write_text(json.dumps(obj,indent=2),encoding='utf8');os.replace(t,p)
def lock_acquire(path):
 fd=os.open(path,os.O_CREAT|os.O_EXCL|os.O_WRONLY)
 with os.fdopen(fd,'w') as f:f.write(str(os.getpid()))
def engine_busy():
 cmd="Get-CimInstance Win32_Process | Where-Object {$_.Name -match '^Godot_v' -or $_.Name -eq 'godot.exe'} | Select-Object ProcessId,Name,CommandLine | ConvertTo-Json -Compress"
 q=subprocess.run(['powershell.exe','-NoProfile','-Command',cmd],capture_output=True,text=True,encoding='utf8',errors='replace',timeout=20)
 if q.returncode: raise RuntimeError('process inventory failed')
 return bool(q.stdout.strip())
def guards(wait_engine=False):
 previous=None
 while True:
  floor=2621440 if wait_engine else 524288
  reason='available memory below '+str(floor)+' KiB' if qa.mem_kib()<floor else None
  if not reason:
   if 'state' in globals() and state.get('stage')=='waiting_resource':
    state['stage']=previous or 'preparing_worker';state.pop('wait_reason',None);save()
   return
  if 'state' in globals():
   if previous is None: previous=state['stage']
   state.update(stage='waiting_resource',wait_reason=reason);save()
  time.sleep(5)
def native_inputs(name):
 import re
 files={P/'project.godot'};todo=[P/'tools'/name,P/'runtime/formal_ecology.tscn']
 while todo:
  f=todo.pop()
  if f in files or not f.is_file():continue
  files.add(f)
  if f.suffix not in ('.gd','.tscn','.tres','.godot'):continue
  for ref in re.findall(r'res://[A-Za-z0-9_./-]+',f.read_text(encoding='utf8',errors='replace')):
   child=P/ref[6:]
   if child.is_file() and child not in files:todo.append(child)
 for f in (P/'runtime/ecology/data').glob('*.json'):files.add(f)
 return {str(f.relative_to(P)):sha(f) for f in files if f.is_file()}
def snapshot():
 files=list((P/'runtime').rglob('*.gd'))+list((P/'runtime').rglob('*.tscn'))+list((P/'runtime/ecology/data').glob('*.json'))+list((P/'tools').glob('*.gd'))+list((P/'tools').glob('*.py'))+[P/'project.godot']
 return {str(f.relative_to(P)):sha(f) for f in files if f.is_file()}
def events(path):
 out=[]
 for s in path.read_text(encoding='utf8',errors='replace').splitlines():
  try:out.append(json.loads(s))
  except ValueError:pass
 return out
def test(folder,name,marker,headless=True):
 guards(True)
 f=P/'tools'/name
 if not f.is_file():return {'pass':False,'reason':'missing test '+name}
 before=native_inputs(name)
 tag=uuid.uuid4().hex[:8]
 log=folder/(name+'.'+tag+'.log')
 args=[str(ENGINE)]+(['--headless'] if headless else [])+['--path',str(P),'--log-file',str(folder/(name+'.'+tag+'.engine.log')),'--quit-after','3600','--script','res://tools/'+name]
 with log.open('wb') as out:
  child=subprocess.Popen(args,cwd=P,stdout=out,stderr=subprocess.STDOUT,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0) if headless else 0)
  try:rc=child.wait(timeout=180)
  except subprocess.TimeoutExpired:
   # Only the process tree launched by this exact Popen, never a player
   # game or another owner's test. Preserve failed native stdout.
   cleanup=subprocess.run(['taskkill.exe','/PID',str(child.pid),'/T','/F'],capture_output=True,text=True,timeout=30)
   try:child.wait(timeout=20)
   except subprocess.TimeoutExpired:raise RuntimeError('owned test cleanup failed PID '+str(child.pid))
   return {'pass':False,'reason':'owned native test exceeded 180s','exit_code':child.returncode,'log':str(log),'test_sha256':sha(f),'cleanup_exit_code':cleanup.returncode}
 raw=log.read_text(encoding='utf8',errors='replace')
 lines=raw.splitlines()
 bad=any('SCRIPT ERROR' in l or l.startswith('FAIL ') or 'Parse Error:' in l for l in lines)
 after=native_inputs(name)
 changed=sorted(k for k in before.keys()|after.keys() if before.get(k)!=after.get(k))
 return {'pass':rc==0 and marker in raw and not bad and not changed,'exit_code':rc,'marker':marker,'found':marker in raw,'script_errors_or_failures':bad,'log':str(log),'test_sha256':sha(f),'inputs_changed_during_run':changed,'stale':bool(changed),'parallel_qa':True}
def worker(folder,pkg,attempt,feedback):
 guards(False); lock_acquire(RUNLOCK)
 try:
  brief=folder/'brief.txt'
  brief.write_text('NG-KANTO bounded supervisor package '+pkg['key']+' attempt '+str(attempt)+'\nCurrent attempt evidence folder: '+str(folder)+'\n'+pkg['task']+'\nRead mandatory AGENTS.md and .godotmaker/FORMAL_ONLY_POLICY.md, then current PLAN.md, CATERPIE_DEVELOPMENT_PLAN.md, CATERPIE_PROGRESS.md, ANIMATION_VISUAL_AUDIT.md, v3 acceptance and relevant actual code. Current v3 map 384x288, 296 founders, 74 ordinary families, no legends, v3 journal, 1/5/10 speed, active G/raid supersede stale v2 and older formal requirements. No reset. Previous package feedback: '+feedback+'\nActual implementation, native Godot tests and raw evidence. Do not modify .godotmaker/kanto_supervisor.py, supervisor state or tools/qa_kanto_formal_v3.gd. Create or repair tools/'+pkg['qa']+' with strict actual behavioral checks; only print '+pkg['marker']+' after all assertions pass, exit nonzero otherwise. Preserve failed logs and prior tests; if existing test asserts a now-supported route is refused, add true negative receipt case and valid positive tests rather than remove protection. No active save access. Reuse existing code and local art; no fabricated receipts. Do not change sandbox or permissions. Check shared ownership before editing; other active work may occur. Read .godotmaker/PARALLEL_WORK_POLICY.md now and before each edit batch. Other workers and Godot processes are NEVER a reason to stop or defer QA. Claim ONLY each exact file being edited via python tools/maker_file_claim.py claim <attempt-folder-basename> <relative-paths>; reread hashes before writing; release after edits. If a file is claimed or changed incompatibly, skip it and work on another unclaimed file or test. Run native/GPU QA concurrently using production scene with autosave disabled before entering tree, transient in-memory state, unique output paths, no active journal access, no shared import/editor writes. If test dependencies change during a run, rerun that gate. Do not stop other processes. Check actual memory before heavy engine work; if temporarily insufficient, continue lightweight source/QA work. Continue substantial implementation until scope passes or a real external blocker prevents further work. Do not stop after a partial fix or report. If native tests are unavailable, continue other safe implementation and specify exact next fixes. Preserve all camera-section streaming, local motion-grid, and existing performance optimizations. If incomplete, identify exact remaining issue for next attempt. Do not report completion merely on code writes. Independent supervisor will execute your test after exit.\n',encoding='utf8')
  env=os.environ.copy();env['PATH']=str(D/'cli/node_modules/.bin')+os.pathsep+str(D/'.venv/Scripts')+os.pathsep+env.get('PATH','');env['GODOT_PATH']=str(ENGINE)
  args=[str(D/'cli/node_modules/.bin/codex.cmd'),'exec','--model',CFG['model'],'-c','model_reasoning_effort=medium','-c','windows.sandbox="unelevated"','--sandbox','workspace-write','--skip-git-repo-check','--json','-o',str(folder/'last_message.txt'),'-']
  with brief.open('rb') as inp,(folder/'events.jsonl').open('wb') as out,(folder/'stderr.log').open('wb') as err:
   child=subprocess.Popen(args,cwd=P,env=env,stdin=inp,stdout=out,stderr=err)
   state.update(stage='worker_running',child_pid=child.pid,run_folder=str(folder));save()
   rc=child.wait()
  ev=events(folder/'events.jsonl'); types={e.get('type') for e in ev}
  err=(folder/'stderr.log').read_text(encoding='utf8',errors='replace')
  usage=next((e.get('usage',{}) for e in reversed(ev) if e.get('type')=='turn.completed'),{})
  return {'exit_code':rc,'turn_completed':'turn.completed' in types,'turn_failed':'turn.failed' in types,'sandbox_error':'setup helper exited' in err,'usage':usage}
 finally:
  try:subprocess.run([sys.executable,str(P/'tools/maker_file_claim.py'),'release-owner',folder.name],cwd=P,capture_output=True,timeout=15)
  finally:RUNLOCK.unlink(missing_ok=True)
def save():state['updated_at']=stamp();atomic(STATE,state)
def main():
 global state
 resume='--resume' in sys.argv
 guards(False);lock_acquire(LOCK)
 try:
  if resume:
   state=json.loads(STATE.read_text(encoding='utf8'))
   assert [x['key'] for x in state['packages']]==[x['key'] for x in PACKAGES]
   run=Path(state['history'][0]['folder']).parent
   for q in state['packages']:
    prior=[h for h in state['history'] if h['package']==q['key']]
    if q['status']=='native_gate_passed':continue
    q['status']='needs_native' if prior and prior[-1]['worker']['turn_completed'] and prior[-1]['worker']['exit_code']==0 and 'gate' not in prior[-1] else 'pending'
   state.update(pid=os.getpid(),stage='resumed',max_total_workers=None,max_attempts_per_package=None,continuation='retry_until_verified_or_explicit_stop')
   state.pop('wait_reason',None);state.pop('error',None);save()
  else:
   run=R/(datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%dT%H%M%SZ')+'-kanto-supervisor-'+uuid.uuid4().hex[:6]);run.mkdir()
   state={'stage':'preflight','pid':os.getpid(),'run_folder':str(run),'started_at':stamp(),'max_total_workers':None,'max_attempts_per_package':None,'packages':[{**p,'status':'pending'} for p in PACKAGES],'history':[],'workers':0,'formal_gate_sha256':sha(GATE),'formal_release':'NOT ACCEPTED; priority scope only','deferred_packages':['remaining_breeding','evolution','remaining_habitat_motion','long_term_formal_acceptance'],'continuation':'retry_until_verified_or_explicit_stop'}
   save()
  print('SUPERVISOR_ACTIVE',os.getpid(),run,flush=True)
  while True:
   try:
    if sha(GATE)!=state['formal_gate_sha256']:
     state.update(stage='waiting_integrity_review',wait_reason='independent formal gate changed; restore or review required');save();time.sleep(60);continue
    # Start any unstarted independent package before waiting on occupied Godot.
    pending=[(i,q) for i,q in enumerate(state['packages']) if q['status'] in ('pending','retry') and float(q.get('retry_after',0))<=time.time()]
    if pending:
     idx,q=pending[0];pkg=PACKAGES[idx];prior=[h for h in state['history'] if h['package']==q['key']]
     attempt=len(prior)+1
     feedback='Continue current source and exact outstanding defects; no prior completed attempt.'
     if prior:
      prev=prior[-1];report=Path(prev['folder'])/'last_message.txt'
      feedback=json.dumps(prev.get('gate',prev['worker']),ensure_ascii=True)+'\nPrevious report:\n'+(report.read_text(encoding='utf8',errors='replace')[-18000:] if report.exists() else '')
     if state.get('self_acceptance_history'):
      feedback+='\nLatest scope review: '+json.dumps(state['self_acceptance_history'][-1],ensure_ascii=True)[-18000:]
     guards(False);state.update(stage='preparing_worker',package=pkg['key'],attempt=attempt)
     q['status']='running';state['workers']+=1;save()
     folder=run/(pkg['key']+'-'+str(attempt)+'-'+uuid.uuid4().hex[:4]);folder.mkdir()
     before=snapshot();result=worker(folder,pkg,attempt,feedback);after=snapshot()
     changed=sorted(k for k in before.keys()|after.keys() if before.get(k)!=after.get(k))
     history={'package':pkg['key'],'attempt':attempt,'worker':result,'changed_files':changed,'folder':str(folder)}
     state['history'].append(history)
     if result['sandbox_error'] or result['turn_failed'] or not result['turn_completed'] or result['exit_code']!=0:
      q['status']='retry';q['retry_after']=time.time()+min(3600,60*2**min(attempt,6));q['failure_reason']='worker_runtime_or_quota'
     else:q['status']='needs_native'
     state['stage']='worker_attempt_recorded';save();continue
    checks=[(i,q) for i,q in enumerate(state['packages']) if q['status']=='needs_native']
    if checks:
     idx,q=checks[0];pkg=PACKAGES[idx]
     history=next(h for h in reversed(state['history']) if h['package']==q['key'])
     state.update(stage='independent_native_check',package=q['key']);save()
     gate=test(Path(history['folder']),pkg['qa'],pkg['marker']);history['gate']=gate
     if gate['pass']:q['status']='native_gate_passed';q.pop('retry_after',None)
     elif gate.get('stale'):
      q['status']='needs_native';q['failure_reason']='native inputs changed during run'
     else:
      q['status']='retry';q['retry_after']=time.time()+(15 if history['changed_files'] else min(1800,120*2**min(history['attempt'],4)))
     save();continue
    if all(q['status']=='native_gate_passed' for q in state['packages']):
     state['stage']='final_prioritized_gates';save()
     final={}
     for pkg in PACKAGES:final[pkg['key']]=test(run,pkg['qa'],pkg['marker'])
     final['formal_v3']=test(run,GATE.name,'KANTO_FORMAL_V3 failures=0')
     state['final_gates']=final
     if all(x['pass'] for x in final.values()):
      state['stage']='self_acceptance_review';save()
      # A technical marker is necessary but not sufficient. A fresh Maker
      # turn must test actual scope, and identify remaining gaps honestly.
      review_dir=run/('self-acceptance-'+uuid.uuid4().hex[:8]);review_dir.mkdir()
      review_pkg={'key':'self_acceptance','qa':'qa_kanto_scope_self_acceptance.gd','marker':'KANTO_SCOPE_SELF_ACCEPTANCE_OK','task': 'Act as Maker self-acceptance reviewer of BOTH priority packages on actual v3 formal scene. Read both original tasks in PLAN.md, latest coverage matrix/reports and native logs. The existing technical gates alone do not prove completion. Independently execute representative actual ingestion and finite resource conservation, all missing aquatic/special/carnivore pathways, natural mixed long-run; verify 9 body templates, at least 79 actually triggered actions, 36 naturally occurring leisure modes, GPU normal-zoom footage and audio/physical contact, performance and detached save/reload. Record concrete failures and exact package ownership. Do not weaken tests or substitute declared coverage/pose fixtures for real behavior. This turn may implement fixes within both task scopes if necessary. Add a genuine scope gate with real assertions; only print success if both packages fully meet the requested scope. Write self_acceptance.json in the folder containing the current brief.txt with status COMPLETE or INCOMPLETE, food_complete boolean, animation_complete boolean, concrete evidence file paths, remaining gaps and raw test exit codes. Never claim GPU visual pass without actually examining rendered frames. If unable to complete, set INCOMPLETE so controller returns to implementation. Preserve user saves and all other work.'}
      result=worker(review_dir,review_pkg,1,json.dumps(final,ensure_ascii=True))
      report_path=review_dir/'self_acceptance.json'
      report={}
      if report_path.is_file():
       try:report=json.loads(report_path.read_text(encoding='utf8'))
       except (ValueError,OSError):pass
      review_gate=test(review_dir,review_pkg['qa'],review_pkg['marker']) if result['exit_code']==0 and result['turn_completed'] and not result['turn_failed'] and report.get('status')=='COMPLETE' and report.get('food_complete') is True and report.get('animation_complete') is True and report.get('remaining_gaps')==[] and report.get('evidence') else {'pass':False,'reason':'scope self-review incomplete'}
      state.setdefault('self_acceptance_history',[]).append({'folder':str(review_dir),'worker':result,'report':report,'gate':review_gate});save()
      if review_gate['pass']:
       final={pkg['key']:test(run,pkg['qa'],pkg['marker']) for pkg in PACKAGES}
       final['formal_v3']=test(run,GATE.name,'KANTO_FORMAL_V3 failures=0')
       state['final_gates']=final;save()
       if all(x['pass'] for x in final.values()):
        state['stage']='priority_self_acceptance_passed';state['formal_release']='priority packages self-accepted; other formal scope deferred';save();return 0
      for q in state['packages']:
       q['status']='retry';q['retry_after']=time.time()+60
       q['failure_reason']='scope self-acceptance requires additional work'
      save();continue
     for q in state['packages']:
      if not final[q['key']]['pass'] or not final['formal_v3']['pass']:q['status']='retry';q['retry_after']=time.time()+60
     save();continue
    state.update(stage='waiting_retry',wait_reason='external blocker or no-progress backoff; automatic retry retained');save();time.sleep(15)
   except (OSError,RuntimeError,subprocess.SubprocessError) as e:
    state.update(stage='waiting_retry',error=str(e));save();time.sleep(60)
    for q in state['packages']:
     if q['status']=='running':q['status']='retry';q['retry_after']=time.time()+60
    save()
 finally:LOCK.unlink(missing_ok=True)
if __name__=='__main__':sys.exit(main())
