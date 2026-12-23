extends "res://tools/qa_partner_close_1234.gd"
func run()->void:
 var w:=fresh();var p:=point(w);var a:=make(w,p,"CATERPIE","SHIELDDUST","TACKLE");var b:=make(w,p+Vector2i.RIGHT,"CATERPIE","SHIELDDUST","TACKLE")
 if a.is_empty() or b.is_empty():check(false,"placement");quit(1);return
 check(w.Experience.overcome(w,a,b.uid,"escape"),"controlled outcome gate initial")
 for i in range(40):w.Relations.remember(a,{"kind":"test_ring","minute":w.minute,"data":{}})
 check(not a.memories.any(func(m):return m.kind=="life_overcame"),"presentation ring actually evicted outcome")
 var c:=clone(w);check(c!=null,"persistent outcome proof survives JSON")
 if c==null:quit(1);return
 var aa:Dictionary=c.animals[a.uid];var old:int=LT.lived(aa,"escape")
 c.minute+=715
 check(not c.Experience.overcome(c,aa,b.uid,"escape") and LT.lived(aa,"escape")==old,"same foe denied despite eviction and reload")
 c.minute+=5
 check(c.Experience.overcome(c,aa,b.uid,"escape") and LT.lived(aa,"escape")==old+1 and aa.life_outcomes.escape.witnesses.size()==1,"12h permits new legitimate experience not new distinct witness")
 var bad:=aa.duplicate(true);bad.life_outcomes.escape.witnesses=[b.uid,b.uid]
 check(not c.Experience.valid(c,bad,c.minute),"forged duplicate witness rejected")
 print("OUTCOME_COOLDOWN ",checks," ",failures);quit(0 if failures.is_empty() else 1)
