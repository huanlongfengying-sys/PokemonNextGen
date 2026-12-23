extends "res://tools/qa_world_market_dec13.gd"
const L=preload("res://runtime/ecology/ecology_world_legacy.gd")
func run():
 if "--old-habitat" in OS.get_cmdline_user_args():old_habitat();return
 if "--habitat-followup" in OS.get_cmdline_user_args():habitat_followup();return
 var admitted:=0
 for species in L.LEGENDARY_HOME:
  var id:String=L.LEGENDARY_HOME[species]
  var w=Session.create_at_epoch(id,720*96)
  if not ck(w!=null,"real home region "+species):continue
  var before:int=w.animals.size()
  var p:Dictionary=w.Profiles.declaration(species)
  var cap:Dictionary=w.RegionalGeneration.capacity_report(w,species)
  print("LEGENDARY_CAPACITY ",species," ",JSON.stringify(cap))
  ck(float(p.hunger_rate)>0 and float(p.thirst_rate)>0,"real physiological needs "+species)
  ck(w.spawn(species,Vector2i(20,20),"GENDERLESS")=="","ordinary spawns still forbidden "+species)
  var uid:String=L.install_legendary(w)
  if uid=="":
   print("LEGENDARY_NOT_ADMITTED ",species," no legal habitat/food")
   ck(not L.legendary_admission(w,species) and w.spawn(species,Vector2i(20,20),"GENDERLESS",false,[],false,true)=="" and w.animals.size()==before and not w.totals.has(L.LEGENDARY_KEY),"no forced admission "+species)
   continue
  admitted+=1
  var a:Dictionary=w.animals[uid]
  ck(w.animals.size()==before+1 and a.species_id==species and a.legendary_origin==id and L.Atlas.uid_origin(uid)==id and a.level>=30,"one native unique rare resident "+species)
  ck(L.install_legendary(w)=="" and w.spawn(species,w.pos(a.cell),"GENDERLESS",false,[],false,true)=="","no duplicate spawn "+species)
  ck(not w.totals.has(L.LEGENDARY_SIGHT_KEY) and not L.legendary_sighting(w,{}),"founding without a witness grants no discovery")
  var witness:=""
  for radius in range(2,9):
   for d in w.DIRS:
    var q:Vector2i=w.pos(a.cell)+d*radius
    if not w.inside(q) or not w.walkable(q) or not w.SpatialMotion.player_clear(w,q,q):continue
    var t:Vector2i=w.pos(a.cell)
    if not w.Habitat.sight_clear(w,Vector3(q.x*32,q.y*32,16),Vector3(t.x*32,t.y*32,16)):continue
    witness=w.spawn("HUMAN",q,"MALE",false,[],false)
    if witness!="":break
   if witness!="":break
  if ck(witness!="","real legal witness body"):
   ck(L.legendary_sighting(w,w.animals[witness]) and w.totals[L.LEGENDARY_SIGHT_KEY].observer==witness,"actual nearby visible body records rare clue")
   ck(not L.legendary_sighting(w,w.animals[witness]),"same witness cannot replay discovery")

  var snap:Dictionary=w.snapshot()
  var next=Session.restore_native(id,JSON.parse_string(JSON.stringify(snap)))
  ck(next!=null and next.snapshot().animals.has(uid),"native serialized legendary "+species)
  var forged:Dictionary=snap.duplicate(true)
  forged.animals[uid].legendary_origin="1,0"
  ck(not L.legendary_records_valid(forged,id),"wrong region origin rejected "+species)
  # No resurrection after a dead native individual is recorded.
  w.die(a,"starvation")
  ck(L.install_legendary(w)=="" and w.totals[L.LEGENDARY_KEY].uid==uid,"death never grants a replacement "+species)
  ck(Session.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"death journal survives "+species)
 ck(admitted>0,"at least one real legendary habitat admitted")
 print("LEGENDARY_ADMITTED ",admitted,"/5")
 done()

func old_habitat():
 var path="res://qa_reports/urban_soak_checkpoint_dec14.json"
 var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
 var env:Dictionary=doc.snapshot
 var dormant:Dictionary=env.regional_world.dormant
 var id:="2,9"
 var known:Dictionary=Session.known_ids(env.ecology,dormant)
 var w=Session.restore_native(id,Session.decode(dormant[id]),known)
 if not ck(w!=null,"old Articuno habitat restores without generation"):done();return
 var before:Dictionary=w.RegionalGeneration.capacity_report(w,"ARTICUNO")
 var start:int=Session.clock(w)
 var goal:=start+480*4
 var deadline:=Time.get_ticks_msec()+45000
 while Session.clock(w)<goal and Time.get_ticks_msec()<deadline:
  Session.advance_remote_toward(w,goal,10000,2)
 var end:int=Session.clock(w)
 var after:Dictionary=w.RegionalGeneration.capacity_report(w,"ARTICUNO")
 print("OLD_HABITAT ",JSON.stringify({"start":start,"end":end,"before":before,"after":after,"reached":end==goal}))
 ck(end>start,"real old habitat clock advanced")
 ck(Session.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())),known)!=null,"continued old habitat snapshot validates")
 # Isolated germination owner on the actual continued resource stocks.
 # This is not a simulated midnight or a claim of whole-habitat recovery.
 var stock_before:=0
 var fertility_before:=0.0
 var soil_keys:Dictionary={}
 for r in w.resources.values():
  if r.kind=="seed":stock_before+=int(r.stock)
 for key in w.soil:
  soil_keys[key]=true
  fertility_before+=float(w.soil[key].fertility)
 var old_count:int=w.resources.size()
 var germ_before:int=w.totals.get("seed_germinated",0)
 w.Entities.germinate(w)
 var germ:int=int(w.totals.get("seed_germinated",0))-germ_before
 var stock_after:=0
 var fertility_after:=0.0
 for r in w.resources.values():
  if r.kind=="seed":stock_after+=int(r.stock)
 for key in w.soil:
  fertility_after+=float(w.soil[key].fertility)
  if not soil_keys.has(key):
   var q:=Vector2i(int(str(key).get_slice(",",0)),int(str(key).get_slice(",",1)))
   fertility_before+=float(w.Entities.soil_default(w,q).fertility)
 print("OLD_GERMINATION ",JSON.stringify({"germinated":germ,"seed_debit":stock_before-stock_after,"soil_debit":fertility_before-fertility_after,"resource_delta":w.resources.size()-old_count}))
 ck(germ>4,"more than four independently legal mature seed piles germinate")
 ck(stock_before-stock_after==germ and fertility_before-fertility_after==3*germ,"each germination debits real seed and fertility")
 ck(Session.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())),known)!=null,"germinated old habitat snapshot validates")
 done()

# Follow actual old habitat through native time only. The separate finite
# observation never replaces the full-city checkpoint or the player save.
func habitat_followup():
 var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/urban_soak_checkpoint_dec14.json"))
 var env:Dictionary=doc.snapshot
 var dormant:Dictionary=env.regional_world.dormant
 var id:="2,9"
 var known:Dictionary=Session.known_ids(env.ecology,dormant)
 var w=Session.restore_native(id,Session.decode(dormant[id]),known)
 if not ck(w!=null,"old real habitat loaded"):done();return
 var start:int=Session.clock(w)
 var before:Dictionary=w.RegionalGeneration.capacity_report(w,"ARTICUNO")
 var old_births:int=w.totals.get("births",0)
 var old_deaths:int=w.totals.get("deaths",0)
 var goal:int=start+1440*96
 var deadline:int=Time.get_ticks_msec()+60000
 while Session.clock(w)<goal and Time.get_ticks_msec()<deadline:
  Session.advance_remote_toward(w,goal,15000,2)
 var end:int=Session.clock(w)
 var snap:Dictionary=w.snapshot()
 var after:Dictionary=w.RegionalGeneration.capacity_report(w,"ARTICUNO")
 print("HABITAT_FOLLOWUP ",JSON.stringify({"start":start,"end":end,"goal":goal,"before":before,"after":after,"births":int(w.totals.get("births",0))-old_births,"deaths":int(w.totals.get("deaths",0))-old_deaths}))
 ck(end>start,"natural old habitat clock advanced")
 ck(Session.restore_native(id,JSON.parse_string(JSON.stringify(snap)),known)!=null,"old habitat followup restores")
 done()
