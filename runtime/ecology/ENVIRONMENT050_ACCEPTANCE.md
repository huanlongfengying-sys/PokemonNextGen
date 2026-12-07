# ENVIRONMENT-050 ? actual ground foraging for existing habitat entities
2026-12-05 08:04 local MST. Actual formal source changes, not a candidate patch.
- Existing 16 entity classes and original asset presentation retained. Added bounded 6-tile route search to existing fungus/moss/spring; uses current resources, route, collision, motor and contact/debit owner. Alternative selected only when closer than the existing primary resource's reported distance or primary unavailable. Ground actors only; no interference with carried stock, explicit defense, active social/tribe or combat commitment. Re-evaluate after physical edge without additional save ledger. Reject underground actor accessing stale surface resource.
- Scope: no new art; reuses ENV049 native-source art and palette, no visual code change. Radius/threshold provisional. Primary distance is existing nearest estimate rather than exact comparative travel time. New alternatives not yet long-term tuned; no extra species/skill or habitat count. Not a frozen project-wide acceptance. No production saves or default flags changed. No publish.
- Godot 4.7.2 current-source four actual headless suites exit 0: ENV050 21, ENV049 46, ENV045 36, ENV039 24 = 127 checks. Real motor travel, remote rejection, no early debit, in-flight restore, contact consumption and exact stock balance for all three resources. No SCRIPT ERROR/FAIL/ERROR markers in selected logs. Controlled needs/start positions are test fixtures, not natural occurrence claims. GPU visuals and long-duration simulation not rerun for this batch.
- Initial local memory 5+ GiB; user authorized 700 MiB minimum, checked before every launch. One preexisting old cave033 process pair remained running; not terminated. New QA run sequentially. Previous falsely reported unavailable connector corrected by actual local edits and engine results.

Source SHA256: 808e28c1202f2c2bef3d9186bd04268580020952b3a55ecf5d224bf7974cce97
Test SHA256: 777c58cdb0621b8605a34ec8b6790a1a97342a3ea6d6ef36049b372d38b09e42
Backup: .environment-050/ecology_habitats049.before.gd
Logs: qa_initial.log, qa_environment049.log, qa_environment045_interactions.log, qa_environment039.log
