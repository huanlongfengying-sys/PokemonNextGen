extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_trainer.gd")
const UI=preload("res://runtime/ecology/ecology_player_ui.gd")
const View=preload("res://runtime/ecology/ecology_player_bag.gd")
const Identity=preload("res://runtime/ecology/ecology_individual.gd")
const V=preload("res://runtime/ecology/ecology_vitals.gd")
var checks:=0
var fails:Array=[]
func ck(ok:bool,label:String)->void:
 checks+=1;print("PASS " if ok else "FAIL ",label)
 if not ok:fails.append(label)
func _initialize():call_deferred("run")
func run():
 if "--no-placeholder-art" in OS.get_cmdline_user_args() or "--art-complete" in OS.get_cmdline_user_args():art_coverage();return
 if "--equivalent-icons" in OS.get_cmdline_user_args():equivalent_icons();return
 var data:Dictionary=Identity.source_data("res://runtime/ecology/data/legacy_items.json")
 var legacy:Dictionary=data.items
 var identity:=Identity.new()
 ck(identity.load_family(true),"actual ecology catalog loaded")
 var c:=identity.catalog
 var missing:Array=[];var differences:Array=[];var pockets:Dictionary={}
 var all:=T.Bag.new(c);var added:=0
 for id in legacy:
  var row:Dictionary=c.get_record("items",id)
  if row.is_empty():missing.append(id);continue
  var ref:Dictionary=legacy[id]
  for key in ref:
   if row.get(key)!=ref[key]:differences.append([id,key,row.get(key),ref[key]])
  if all.add(id):added+=1
  var pocket:int=row.pocket;pockets[pocket]=int(pockets.get(pocket,0))+1
 ck(data.compiled_count==7068 and data.runtime_sources.size()==312 and legacy.size()==7380 and missing.is_empty() and added==7380,"every exact old ID admits inventory")
 print("EFFECTIVE_OVERRIDES ",JSON.stringify(differences))
 ck(differences.all(func(d):return (d[0].ends_with("APRICORN") and d[1]=="pocket" and d[2]==6 and d[3]==5) or (d[0] in ["LEPPABERRY","HOPOBERRY"] and d[1]=="real_description")),"only existing apricorn and stamina berry adaptations")
 var listed:=0
 for i in range(1,10):listed+=all.pocket(i).size()
 ck(listed==7380,"all items appear in nine inventory categories")
 var restored:=T.Bag.new(c)
 ck(restored.restore(JSON.parse_string(JSON.stringify(all.snapshot()))) and restored.snapshot()==all.snapshot(),"all 7380 item counts survive serialization")
 ck(not all.add("NOT_AN_ITEM") and not all.add("FLYITEM"),"unknown IDs and duplicate key item rejected")
 ck(c.has_record("items","ECO_WOOD") and c.has_record("items","ECO_BUILD_WALL"),"new ecology inventory retained")
 var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/legacy_item_icons.json"))
 var paths:Dictionary={};var icon_bad:Array=[]
 for id in legacy:
  var r:Dictionary=manifest.rows.get(id,{})
  if r.get("file","")=="":icon_bad.append(id);continue
  paths[r.file]=true
 for file in paths:
  var im:=Image.load_from_file(ProjectSettings.globalize_path("res://runtime/pokemon_art/items/"+file))
  if im==null or im.is_empty():icon_bad.append(file)
 ck(icon_bad.is_empty() and manifest.rows.size()==7380,"all icon routes resolve to actual Godot-decodable PNGs")
 print("ICON_COVERAGE ",JSON.stringify(manifest.coverage)," unique=",paths.size()," bad=",icon_bad)
 var w:=S.create_at_epoch("7,5",720*96)
 if w==null or not w.initialized:quit(2);return
 ck(T.register(w,T.PLAYER,10),"native trainer registered")
 var p:=Vector2i(-1,-1)
 for y in range(5,w.map_height-5):
  for x in range(5,w.map_width-5):
   var q:=Vector2i(x,y)
   if w.walkable(q) and w.SpatialMotion.player_clear(w,q,q):p=q;break
  if p.x>=0:break
 if p.x<0:quit(2);return
 var uid:=w.spawn("PIKACHU",p,"FEMALE",false,[],true)
 if uid=="":quit(2);return
 var a:Dictionary=w.animals[uid]
 T.bind(w,a,T.PLAYER,"POKEBALL",true)
 var baseline:=S.restore_native("7,5",JSON.parse_string(JSON.stringify(w.snapshot())))
 ck(baseline!=null,"baseline native regional save valid before using items")
 baseline=null
 var b=T.bag(w,T.PLAYER)
 for id in ["POTION","ANTIDOTE","ETHER","CHARCOAL","TWISTEDSPOON","RARECANDY","REVIVE","FLYITEM"]:
  ck(b.add(id,1),"real ledger accepts "+id)
 var machine:=""
 for id in legacy:
  var row:Dictionary=legacy[id]
  if T.party_item_mode(w,id)=="machine" and row.move in w.individual.species(a).tutor_moves and not a.moves.any(func(m):return m.id==row.move) and w.individual.catalog.has_record("moves",row.move):
   machine=id;break
 ck(machine!="" and b.add(machine),"compatible real machine")
 w.trainers[T.PLAYER].bag=b.snapshot()
 a.hp=maxi(1,V.maximum(a)-25);a.hp_residual=-0.25
 var old_hp:=float(a.hp)+float(a.hp_residual)
 var view:=View.new();root.add_child(view);await process_frame
 view.open_with(w);view.set_pocket(2)
 var ix:=-1
 for i in range(view.list.item_count):
  if view.list.get_item_metadata(i)=="POTION":ix=i;break
 ck(ix>=0,"native bag shows newly imported potion with original name and icon")
 if ix>=0:
  view.list.select(ix);view.list.item_selected.emit(ix)
  ck(view.action.visible and view.item_art.texture!=null,"real bag has usable item and decoded art")
  view.action.pressed.emit()
  ck(view.item_targets.item_count>0,"actual target selector")
  if view.item_targets.item_count>0:view.item_targets.id_pressed.emit(0);view.item_targets.hide()
 ck(T.bag(w,T.PLAYER).quantity("POTION")==0 and is_equal_approx(float(a.hp)+float(a.hp_residual),minf(V.maximum(a),old_hp+20.0)),"UI pays one potion and updates canonical fractional HP")
 a.status="POISON";a.status_turns=3
 ck(T.use_party_item(w,T.PLAYER,uid,"ANTIDOTE").ok and a.status=="NONE" and T.bag(w,T.PLAYER).quantity("ANTIDOTE")==0,"antidote consumes once and clears real status")
 a.energy=35.0
 ck(T.use_party_item(w,T.PLAYER,uid,"ETHER").ok and a.energy==55.0 and T.bag(w,T.PLAYER).quantity("ETHER")==0,"ether adapts to existing stamina balance")
 ck(T.use_party_item(w,T.PLAYER,uid,"CHARCOAL").ok and a.held_item=="CHARCOAL" and T.bag(w,T.PLAYER).quantity("CHARCOAL")==0,"held item moves from bag to actual actor")
 ck(T.use_party_item(w,T.PLAYER,uid,"TWISTEDSPOON").ok and a.held_item=="TWISTEDSPOON" and T.bag(w,T.PLAYER).quantity("CHARCOAL")==1,"held exchange preserves stock")
 ck(T.use_party_item(w,T.PLAYER,uid,"","take").ok and a.held_item=="" and T.bag(w,T.PLAYER).quantity("TWISTEDSPOON")==1,"held item returns to bag")
 if machine!="":
  var row:Dictionary=legacy[machine]
  var result:=T.use_party_item(w,T.PLAYER,uid,machine)
  ck(result.ok and a.moves.any(func(m):return m.id==row.move) and T.bag(w,T.PLAYER).quantity(machine)==(0 if row.consumable else 1),"native exact machine learning and debit "+machine)
 var crossover:Dictionary=Identity.source_data("res://runtime/ecology/data/legacy_crossover_machines.json").items
 var native_count:=0;var blocked:=0
 var cb=T.bag(w,T.PLAYER)
 for id in crossover:
  if cb.add(id) and legacy[id].move==crossover[id].move and legacy[id].has("legacy_requirements") and manifest.rows[id].mode=="shared_machine":native_count+=1
 w.trainers[T.PLAYER].bag=cb.snapshot()
 var before_moves:Array=a.moves.duplicate(true)
 var before_cross:Dictionary=cb.snapshot()
 for id in crossover:
  if not T.use_party_item(w,T.PLAYER,uid,id,"machine").ok:blocked+=1
 ck(crossover.size()==106 and native_count==106 and blocked==106 and T.bag(w,T.PLAYER).snapshot()==before_cross and a.moves==before_moves,"all 106 source-specific machines imported and unimplemented effects fail without debit")
 var lv:int=a.level
 ck(T.use_party_item(w,T.PLAYER,uid,"RARECANDY").ok and a.level==lv+1,"real experience/level changes")
 var before:Dictionary=T.bag(w,T.PLAYER).snapshot()
 ck(not T.use_party_item(w,T.PLAYER,uid,"FLYITEM").ok and T.bag(w,T.PLAYER).snapshot()==before,"unported special item does not disappear")
 ck(not T.use_party_item(w,T.PLAYER,uid,"REVIVE").ok and T.bag(w,T.PLAYER).quantity("REVIVE")==1,"no-effect revive not consumed")
 view.close();root.remove_child(view);view.free()
 var state:Dictionary=w.snapshot()
 var copy:=S.restore_native("7,5",JSON.parse_string(JSON.stringify(state)))
 var saved_ok:=copy!=null
 print("WORLD_RESTORE_DIAG ",saved_ok)
 if saved_ok:print("RESTORED_MOVES ",JSON.stringify(copy.animals[uid].moves)," EXPECTED_MOVES ",JSON.stringify(a.moves)," BAG_EQUAL ",copy.trainers[T.PLAYER].bag==w.trainers[T.PLAYER].bag)
 var restored_moves:bool=saved_ok and copy.animals[uid].moves.size()==a.moves.size()
 if restored_moves:
  for i in range(a.moves.size()):
   var m:Dictionary=copy.animals[uid].moves[i];var n:Dictionary=a.moves[i]
   if m.id!=n.id or int(m.pp)!=int(n.pp) or int(m.pp_ups)!=int(n.pp_ups):restored_moves=false
 ck(saved_ok and copy.trainers[T.PLAYER].bag==w.trainers[T.PLAYER].bag and restored_moves,"native world snapshot restores real used/held item state")
 print("LEGACY_ITEM_RESULT ",JSON.stringify({"checks":checks,"fails":fails,"items":legacy.size(),"pockets":pockets,"new_total":c.tables.items.size(),"unique_pngs":paths.size(),"machine":machine,"display":DisplayServer.get_name()}))
 quit(0 if fails.is_empty() else 1)


func equivalent_icons():
 var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/legacy_item_icons.json"))
 var count:=0
 for id in manifest.rows:
  var row:Dictionary=manifest.rows[id]
  if row.mode!="shared_equivalent":continue
  count+=1
  var original:Dictionary=manifest.rows.get(row.alias,{})
  var texture=UI.legacy_icon(id);var donor=UI.legacy_icon(row.alias)
  ck(not original.is_empty() and row.file==original.file and texture!=null and is_same(texture,donor) and row.file!="000.png","actual shared decoded original texture "+id)
 ck(count>=4 and count==int(manifest.coverage.get("shared_equivalent",0)),"manifest aliases correspond to actual rows")
 print("EQUIVALENT_ICONS ",checks," ",fails);quit(0 if fails.is_empty() else 1)

# Distinguish no misleading fallback from actual complete artwork.
# A missing PNG never counts as a successful art result.
func art_coverage():
 var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/legacy_item_icons.json"))
 var missing:Array=[];var fake:Array=[];var bad:Array=[];var alias_bad:Array=[];var decoded:Dictionary={}
 for id in manifest.rows:
  var row:Dictionary=manifest.rows[id]
  var file:String=row.get("file","")
  if row.mode=="generic_fallback" or file.get_file().to_lower()=="000.png":fake.append(id)
  if row.mode=="missing":
   missing.append(id)
   if file!="" or UI.item_icon(id)!=null:bad.append(id)
   continue
  if file=="" or not manifest.sources.has(file):bad.append(id);continue
  if not decoded.has(file):
   var image:=Image.load_from_file(ProjectSettings.globalize_path("res://runtime/pokemon_art/items/"+file))
   decoded[file]=image!=null and not image.is_empty()
  if not decoded[file]:bad.append(id)
  if row.mode=="shared_source_art":
   if UI.legacy_icon(id)==null or not is_same(UI.legacy_icon(id),UI.legacy_icon(row.alias)):alias_bad.append(id)
 ck(fake.is_empty(),"zero generic placeholder routes")
 ck(bad.is_empty(),"all declared art decodes; missing rows return no false texture")
 ck(alias_bad.is_empty(),"source-declared shared art uses the same original image")
 ck(UI.item_icon("NOT_A_REAL_ITEM_ICON")==null,"unknown item cannot turn into a Pokeball")
 for id in ["BADGECASE","ENCOUNTERS","HEALMACHINE","IN_DUGTRINITE","IN_GOLURKITE2","IN_EXTERMINATORLICENSE","DM_LIFE_CRYSTAL"]:
  var icon:=UI.item_icon(id)
  var original:=Image.load_from_file(ProjectSettings.globalize_path("res://runtime/pokemon_art/items/"+str(manifest.rows[id].file)))
  var rendered:Image=icon.get_image() if icon!=null else null
  ck(rendered!=null and not rendered.is_empty() and original!=null and rendered.get_size()==original.get_size() and rendered.get_data()==original.get_data(),"verified source native UI pixels "+id)
  if rendered!=null and not rendered.is_empty():
   var first:=rendered.get_pixel(0,0);var distinct:=false
   for y in range(rendered.get_height()):
    for x in range(rendered.get_width()):
     if rendered.get_pixel(x,y)!=first and rendered.get_pixel(x,y).a>0:distinct=true;break
    if distinct:break
   ck(distinct,"nonblank source art "+id)
   if id=="DM_LIFE_CRYSTAL":
    var clear:=false;var visible_pixel:=false
    for y in range(rendered.get_height()):
     for x in range(rendered.get_width()):
      var alpha:=rendered.get_pixel(x,y).a;clear=clear or alpha==0.0;visible_pixel=visible_pixel or alpha>0.5
    ck(clear and visible_pixel and rendered.get_size()==Vector2i(32,32),"licensed crystal has transparent background and actual visible pixels")
 print("ART_COVERAGE ",JSON.stringify({"total":manifest.rows.size(),"missing":missing.size(),"fake":fake.size(),"bad":bad,"alias_bad":alias_bad,"unique_decoded":decoded.size()}))
 if "--art-complete" in OS.get_cmdline_user_args():ck(missing.is_empty(),"complete artwork for every admitted legacy item")
 quit(0 if fails.is_empty() else 1)
