extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const M=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const T=preload("res://runtime/ecology/ecology_social_traits.gd")
func _initialize():call_deferred("run")
func run():
 var known:Dictionary={}
 if not "--legacy-unscoped-restore" in OS.get_cmdline_user_args():
  var cp:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/partner_regional_bounded_1131_dec13.json"));var directory:=S.identity_directory(cp.states);cp.clear()
  known=directory.known
 var states:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/partner_natural_life_branches_1302.json")).branches
 for region in states:
  var state:Dictionary=states[region];var w:=M.Ledger.new(state,region)
  for a in w.animals.values():
   if not a.alive or a.hp<=0 or a.is_egg or a.attached!="" or a.has("underground") or not M.Profiles.mobile(a) or a.energy<12:continue
   for b in w.animals.values():
    if b.uid==a.uid or not b.alive or b.hp<=0 or b.is_egg or b.has("underground"):continue
    var p:=w.pos(a.cell);var q:=w.pos(b.cell);var dist:=Vector2(p-q).length()*32.0
    if dist>192 or dist<64 or not w.Defense.senses_enemy(w,a,b):continue
    var old:int=T.lived(a,"escape");var energy:float=a.energy
    if not M.risk_retreat(state,w,a,q,20,"",b.uid):continue
    var moved:=w.distance(p,w.pos(a.cell));var after:=Vector2(w.pos(a.cell)-q).length()*32.0
    if after<=192 or moved<2 or T.lived(a,"escape")==old:continue
    print("RETREAT_NATURAL_PAIR ",region," ",a.uid," ",a.species_id," threat=",b.uid," ",b.species_id," ",p," -> ",a.cell," distance=",dist," -> ",after," energy=",energy," -> ",a.energy," experience=",old," -> ",T.lived(a,"escape")," elapsed=",w.last_supply_minutes)
    var restored:=S.restore_native(region,JSON.parse_string(JSON.stringify(state)),known)
    print("RESTORE ",restored!=null)
    quit(0 if restored!=null and energy>a.energy and moved>=2 else 1);return
 print("NO_NATURAL_PAIR");quit(1)

