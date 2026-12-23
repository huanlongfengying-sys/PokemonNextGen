extends AcceptDialog
const B=preload("res://runtime/ecology/ecology_buildings.gd")
const UI=preload("res://runtime/ecology/ecology_player_ui.gd")
var game
var world
var uid:=""
var list:ItemList
var button:Button
var status:Label
var filter:LineEdit
var selected:=""
var box_mode:=false
var stamp:=""
var elapsed:=0.0
func _ready():
 title="宝可梦电脑";ok_button_text="关闭";theme=UI.compact_theme()
 var panel:=PanelContainer.new();panel.add_theme_stylebox_override("panel",UI.compact_skin());add_child(panel)
 var col:=VBoxContainer.new();panel.add_child(col)
 var row:=HBoxContainer.new();col.add_child(row)
 for pair in [["随行队伍",false],["寄存空间",true]]:
  var tab:=Button.new();tab.text=pair[0];row.add_child(tab)
  var mode:bool=pair[1]
  tab.pressed.connect(func():box_mode=mode;selected="";refresh(true))
 filter=LineEdit.new();filter.placeholder_text="搜索伙伴名称或物种";col.add_child(filter);filter.text_changed.connect(func(_v):refresh(true))
 status=Label.new();col.add_child(status)
 list=ItemList.new();list.custom_minimum_size=Vector2(260,180);list.size_flags_vertical=Control.SIZE_EXPAND_FILL;list.add_theme_stylebox_override("panel",UI.compact_skin(Color("dde8f0"),3));col.add_child(list)
 list.item_selected.connect(func(i):selected=str(list.get_item_metadata(i));update_button())
 button=Button.new();col.add_child(button);button.pressed.connect(transfer)
 hide()
func open_for(g,id:String):
 game=g;world=g.ecology;uid=id;selected="";box_mode=false;filter.text="";stamp="";refresh(true);UI.dock_dialog(self,Vector2i(330,380))
func update_button():
 button.text="取回随行队伍" if box_mode else "存入寄存空间"
 var a:Dictionary=world.animals.get(selected,{}) if world!=null else {}
 button.disabled=a.is_empty() or not world.Trainer.contained(a) or a.is_egg or world.Trainer.stored(a)!=box_mode or box_mode and world.Trainer.slot(world,world.Trainer.PLAYER)<0 or not B.power_active(world,world.resources.get(uid,{}))
func refresh(force:bool=false):
 if game==null or world!=game.ecology or not B.near(world,world.resources.get(uid,{}),game.cell) or not B.same_level(world,world.resources[uid],world.Trainer.PLAYER):hide();return
 var team:Array=world.Trainer.team(world,world.Trainer.PLAYER);var box:Array=world.Trainer.boxed(world,world.Trainer.PLAYER)
 var active:=B.power_active(world,world.resources[uid])
 var key:=str(team)+str(box)+str(active)+str(box_mode)+filter.text
 if not force and stamp==key:return
 stamp=key
 status.text="队伍 %d/6 · 寄存 %d/%d · %s"%[team.size(),box.size(),world.Trainer.STORAGE_LIMIT,"已供电" if active else "未供电"]
 list.clear();var index:=-1;var query:=filter.text.to_lower()
 for id in (box if box_mode else team):
  var a:Dictionary=world.animals[id]
  var name:String=str(a.get("nickname",""))
  if name=="":name=world.Profiles.name_of(a.species_id)
  if query!="" and not (name.to_lower().contains(query) or a.species_id.to_lower().contains(query)):continue
  list.add_item("%s · Lv.%d%s"%[name,int(a.level)," · 球内" if world.Trainer.contained(a) else " · 场上"])
  list.set_item_metadata(list.item_count-1,id)
  if selected==id:index=list.item_count-1
 if index<0 and list.item_count>0:index=0
 if index>=0:list.select(index);selected=str(list.get_item_metadata(index))
 else:selected=""
 update_button()
func transfer():
 if game==null or world!=game.ecology or not game.trainer_input_ready() or world.biology_pending() or game.human_fight.active():return
 if game.building_action(world.resources.get(uid,{}),"service:"+("withdraw" if box_mode else "deposit")+":"+selected):
  game.live_save_dirty=true;game._commit_autosave()
 refresh(true)
func _process(delta):
 if not visible:return
 elapsed+=delta
 if elapsed>=0.25:elapsed=0.0;refresh()
