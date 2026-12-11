# 100 distinct bug repair ledger — 2026-12-10
Scope: canonical Godot project only; no persistent QA saves or official save mutation. Count only independent root causes, with pre-fix FAIL and post-fix PASS, not individual assertions. Earlier work is excluded.

## Batch 1 — 15 confirmed
Baseline: bug100_batch01_before_retry_dec10.log (32/48); final: bug100_batch01_after_retry_dec10.log (48/48).
001 zero-benefit consumable; 002 legacy dead physiology; 003 invalid negative/nonfinite work cost; 004 fractional bag exchange; 005 stack overflow; 006 amplified small damage; 007 pressure sensor stale logical position; 008 missing soil treated as saturated; 009 fuel generator emitted light; 010 provisional indicator self-trigger; 011 consecutive timer pulses missed; 012 thermal cache ordering; 013 missed last fuel interval; 014 same-phase vapor reprocessing; 015 empty ambient stamp after filtering.

## Batch 2 — 7 confirmed
Baseline: bug100_batch02_before_retry_dec10.log (42/53); final: bug100_batch02_after_dec10.log (54/54).
016 opaque wall light leak; 017 torch burns in locally illuminated area; 018 interior window creates sunlight; 019 empty spring hides stocked spring; 020 rest uses sleep multiplier; 021 counter misses wired inputs; 022 floor mismatch during crafting.
Toilet candidate passed before changes; excluded. Spring fixture isolated from canonical state; actual deck movement used in crafting test.

## Batch 3 — 5 confirmed
Baseline: bug100_batch03_before_dec10.log (33/38); final: bug100_batch03_after_dec10.log (38/38).
023 fabricated sediment stock without solute ledger; 024 powered interval mismatched settlement; 025 unsupported roof accepted on restore; 027 hoist ignored actual terrain height; 028 one vent counted twice for one room.
Candidate 026 shelter range passed baseline; excluded. The height fixture uses an isolated in-memory terrain edit, not a persistent world. Roof support validation now uses incoming resource dictionary, and unchanged legitimate snapshot passes.

## Regression after batch 2
qa_primitives42_dec10 114/114; qa_building_controls_dec10 48/48; qa_remaining_facilities_dec10 96/96; qa_building_composition_dec10 107/107; qa_building_vertical_dec10 51/51. Legacy qa_formal_survival_dec09 2/4: native bag registration and accessible-tree fixture failed, cause pending; not certified.

Confirmed total: 27/100. No completed target claim.

## Batch 4 — 6 confirmed
Baseline: bug100_batch04_before_final_dec10.log (7/13); final: bug100_batch04_after_dec10.log (13/13).
029 alternate production station ignored by residents; 030 supported material sources omitted from NPC search; 031 broad spatial bucket mistaken for exact station radius; 032 deceased worker blocks station; 033 saved production job lacks required station/fuel context; 034 invalid human memory timestamps.
Candidate 035 portable recipe already preferred; excluded. Fixture spawns resident before constructing adjacent mount, ensuring physical readiness. NPC and settlement station catalog share the same authoritative building match and distance query.
Confirmed total through batch 4: 33/100.

## Batch 5 — 5 confirmed
Baseline: bug100_batch05_before_retry_dec10.log (19/24); final: bug100_batch05_after_dec10.log (24/24).
036 autopilot ignores connected non-barrel water fixtures; 037 rampage registry ignored by sleep threat check; 038 planner returns walking paths across impassable height edges; 039 autopilot rejects real planter plots; 040 auto gathering selects sources refused by authoritative material executor (nest reservation).
Candidate 041 cave carried drink loop not confirmed: accessible cave entry fixture unavailable; excluded. Autopilot now shares station matching/catalog and plant admission with actual executors, without counting duplicate alias repair.
Confirmed total: 38/100.
Regression after batch 4: settlement waste 13/13, skill sediment 22/22, building composition 107/107. Legacy human brain suite has four failed behavioral assertions and invalid access to obsolete snapshot.player_mind; interrupted its own hung process. Not certified.

## Batch 6 — 1 confirmed
042 dormant human collection entered native ground_blockers because approach_site expanded the radius to 25, bypassing the radius==24 dispatch. Baseline: bug100_regression_b4_qa_human_settlement_dec09.log contained SCRIPT ERROR from move_to/approach_site/collect. Repair forwards the real radius into the existing paid strategic movement callback, including rejection when no callback owns movement. Targeted: bug100_batch06_after_dec10.log PASS both assertions; settlement full regression bug100_batch06_settlement_after_dec10.log 27/27, exit 0 and no script errors.

## Checkpoint
39 independent confirmed fixes out of 100. 61 remain; target not met. Three candidate IDs (026,035,041) excluded. Prior native human regression 18/19; original atlas visibility assertion not yet diagnosed. Legacy human brain and survival regressions not certified as stated above. No GPU / full-duration performance certification. Each batch tested at its own revision, not one final full-suite certification. Procedural deviation: batch03 QA file first created before its claim; immediately claimed afterward; production modifications claimed before editing. No persistent QA save or official save modification.

## Batch 7 — 5 confirmed
Baseline: bug100_batch07_before_dec10.log (17/22); final: bug100_batch07_after_dec10.log (22/22, exit0).
043 native human berry intake bypassed actual medicinal/physiological transaction; 044 direct thermal influence crossed opaque wall; 045 nearer unlit station obscured usable hot station; 046 portable work received unrelated ground bench discount from upstairs; 047 nonfinite completed project counter passed validation.
Manual player food now uses the actual native body; resident consumption shares Berries.nutrition. Station duration carries owner through native/dormant paths; thermal influence reuses existing bounded wall occlusion. Fixture uses paid structures, native deck movement, actual food request, and canonical restore. Count 44/100. Old QA scripts require current native-avatar contracts, not forced product rollback.

## Batch 8 — 5 confirmed
Baseline: qa_bug100_batch08_dec10_before.log (6/10), qa_bug100_payday_dec10_before.log (13/15; repeated settlement and consequential restore failed).
Final: qa_bug100_batch08_dec10_after.log (10/10) and qa_bug100_payday_dec10_after.log (15/15).
048 full inventory allowed needless harvest and false collection; 049 old fruit pile spoiled newly harvested fruit; 050 fractional job coordinate silently truncated; 051 dead crop advertised as food; 052 repeated actual battle money settlement minted funds and invalidated restore.
Craft UI now uses same duration as executor; native crop planner shares can_plant. Those are followup parity changes to 046/039, not extra counted bugs. Actual payday test uses real move, finishing hit, repeated settlement, canonical restore. Total 49/100.

## Batch 9 — 1 confirmed
053 legitimate payday settlement could not be restored after the 500-event ring evicted its original hit/funding records. Actual native battle followed by real trainer mode events. Baseline bug100_batch09_money_before.log 18/19; final bug100_batch09_money_after.log 19/19. Retained proof still checked; only full bounded prefix with absent session start and older hit serial may lack witnesses. Missing contributions bounded by level 1..100 and 5 currency per level, possible pruned bonus allowed. No exact historical reconstruction when witnesses are gone.
## Batch 10 — 3 confirmed
054 resident walked away from adjacent stocked tank because farther fixture occurred earlier in spatial index; 055 only two nearest sides checked, despite actual route to third/fourth; 056 active native player station job ignored by resident station reservation. Baseline bug100_batch10_before.log 13/16; final bug100_batch10_after.log 16/16. Paid real tanks, actual stored water, live route blockers, native reservation.
Confirmed total 53/100. Candidate numbers 026,035,041 remain excluded.

## Checkpoint at 18:34 MST
Final selected cross-batch native regression: batch07 22/22, batch08 10/10, money-tail 19/19, batch10 16/16, components24 130/130, human settlement 27/27. All six exited 0; no SCRIPT ERROR, Parse Error, or ERROR found by the runner. 224/224 assertions, not 224 independent fixes. Confirmed unique total 53/100 (14 new this turn); 47 remain.
Known limitations: old human brain/survival/visibility QA still needs migration to current native contracts; no final full-suite GPU or long-duration performance certification. Station catalog preference tested but farther lit-station execution when an adjacent cold station exists still needs end-to-end validation. Fruit stacks with distinct harvest timestamps require separate available space; retained money receipts are strict, pruned history can only be bounded, not fully reconstructed. No official save modification.

## Batch 11 — 5 confirmed
057 Settlement.owner ignored player-avatar inventory identity; 058 manual native player remained eligible for autonomous settlement assignments; 059 adjacent cold fire prevented reaching available lit fire; 060 satiated injured native player could not use medicinal berry; 061 fully dormant carried supply branch unreachable below continue. Baseline qa_bug100_batch11_dec10_before.log 6/12 and qa_bug100_dormant_dec10_before.log 3/4. First after run 11/12: immediate walking assertion was overstrict because farm activity may occur first, but actual cooking passed; revised acceptance requires actual walk, arrival at lit fire, exact output and cold fire remaining off, all pass qa_bug100_batch11_dec10_final.log 11/11. Dormant after 4/4, native restore passes. Shared settlement owner delegates once; direct control excludes labor.
## Batch 12 — 2 confirmed
062 two lit adjacent fires selected first rather than sufficient remaining fuel; 063 natural adjacent potable water ignored in favor of distant tank. Baseline bug100_batch12_before.log 17/19; final bug100_batch12_after.log 19/19. 064 cross-floor settlement transfer negative assertion already passed baseline, excluded; does not prove all floor/transfer combinations. Actual paid fires/tank and bank stock. Native water options now ranked together by distance to contact.
Confirmed total 60/100. Candidate IDs 026,035,041,064 excluded.

Batch 12 selected regression: batch10 16/16, batch11 11/11, dormant supply 4/4, human settlement 27/27, batch07 22/22. All exit0, no script errors; 80/80.
## Batch 13 — 3 confirmed
065 manually controlled player held prior partial public project indefinitely; 066 original still-valid reserved fire rejected on resume after another fire was lit; 067 manual UI job station invisible to residents. First baseline fixture had failed arrival; corrected actual placement and walked resident to the work site. Corrected baseline bug100_batch13_before_retry.log 14/17; after 17/17. Exact station UID now used for work validation and completion (including manual and native). Manual scene job exposes transient station reservation, clears on completion/cancel; no new saved state. Cancelled partial labor has no fabricated output or material loss; new worker gets new assignment.
## Batch 14 — 1 confirmed
068 actual manual and auto production could overlap on control toggle; manual requests now switch native body to manual, enabling auto cancels pending manual crafting. Expanded test checks reverse resident reservation also; baseline bug100_batch14_before.log 20/21, after bug100_batch14_after.log 21/21. Shared building station_busy is used by native and resume paths as well as manual admission. Confirmed total 64/100 (11 newly fixed this turn); 36 remain, excluded candidates 026,035,041,064. No formal save modification.

Final selected regression after batch14: batch11 11/11, batch12 19/19, batch10 16/16, human settlement 27/27, dormant 4/4. All five exit0, no SCRIPT ERROR, Parse Error, or ERROR detected by runner. Together with batch14 21/21, 98/98 assertions at this checkpoint. Not a full-suite GPU or long-duration certification. Manual station reservation is transient because the scene's manual crafting job is transient; switching to manual cancels autonomous partial work, switching to auto cancels manual craft without charging unfinished recipes. Older survival/brain/visibility QA remains unresolved; no official saves changed. 64 unique confirmed fixes, 36 remain.

## Batch 15: native identity and reproduction (6 independent roots; 70/100)
- 069 native player avatar custody admission; 070 repeated paid throw token settlement; 071 noncanonical mineral source/eater identity; 072 sated mineral consumption; 073 noncanonical egg predator; 074/075 shared Ditto reproductive parent selection (one root).
- Before: bug100_batch15_before.log 10/19, exit 1. After: bug100_batch15_after.log 20/20, exit 0. Test 075 is same root as 074, not counted separately. No formal save touched.

## Batch 16: resource and cave transaction boundaries (4 roots; 74/100)
- 076 stale habitat deposit; 077 invalid predator memory schema; 078 cave food approach incorrectly returns failure after motion queued; 079 native cave salvage uses obsolete cave player record.
- Before 10/14 exit 1; after 14/14 exit 0. Cave fixtures use controlled poses on actual constructed connected floor, not entrance locomotion acceptance. No formal save touched.

## Checkpoint after batch 16
Final selected regression: batch15 20/20, batch16 14/14, unified cave intake 18/18, all exit 0 (52/52). Confirmed 74/100, 26 remain. Batch17 baseline 11/16: 080 wrong inventory owner, 081 stale surface contact, 082 road cost affects upper deck reproduced; 083 seam fixture failed target placement, not confirmed. Production patch request blocked before execution; none of batch17 is counted. Terminal retained-session limit was encountered repeatedly; desktop fallback did not create project files. No formal save changed. Ditto family-specific fertility and clutch costs use non-Ditto parent when paired with Ditto. No full GPU or long-duration acceptance.

## Batch 17 completed (4 roots; 78/100)
- 080 cross-owner inventory/needs binding, 081 stale surface contact for collection/drinking, 082 surface road movement cost leaks into deck/cave, 083 same-world display partition blocks native interactions. First three baseline failed in bug100_batch17_before.log; corrected seam placement baseline bug100_batch17_seam_before.log 15/16. Final bug100_batch17_after.log 16/16 exit0. Shared actual contact, owner_body and surface_owner_at; legacy non-native adapter retained. No formal save touched.

## Batch 18 completed (5 roots; 83/100)
- 084 cave carried-supply deposit canonical identity; 085 sated cache consumption; 086 human cave seep ignored; 087 dry river retained aquatic passability; 088 unbounded future KO deadline. Candidate 089 passed baseline, excluded. Before bug100_batch18_before.log 14/19 exit1; after bug100_batch18_after.log 20/20 exit0. Real generated regions 7,5 and 0,6, actual seed collection, entry and natural water debit; controlled legal interior poses and finite dry-water return. No formal save touched.

## Batch 19 completed (4 roots; 87/100)
- 090 healed actors permanently excluded from low-cost archive; 091 explicit rampage excluded stationary native bodies; 092 bridge standing bodies used water temperature; 093 one frozen cell blocked entire underground river inflow. Before bug100_batch19_before.log 12/16, after bug100_batch19_after.log 17/17 exit0; actual paid hit and bridge placement, native generated water source with controlled partial freeze. No formal save touched.

## Batch 20 completed (1 root; 88/100)
- 094 same-minute loose fruit merged across distinct parent shrubs, corrupting seed-return provenance. Real planted and soil-paid second crop, two actual harvest transactions: before BUG094 FAIL, after 4/4 exit0. Require matching source in the existing pile admission. Candidate 095 cached depleted seep source remains unverified: no qualifying dual-basin natural cave in the fixture; no production change, not counted.

Selected cross-batch regression after batch19: dormant 4/4, human settlement 27/27, unified cave intake 18/18, cave river remains 49/49; 98/98, all exit0. Log scan found no script/parse/runtime ERROR markers. Batches17-20 targeted after-fix 16+20+17+4=57 assertions; 155 targeted and regression assertions across checkpoints, not a single full-suite certification. 14 independent roots confirmed this turn; 88/100 cumulative, 12 remain. No formal save changes. Controlled fixture poses, water depletion/partial ice and soil growth conditions are not full-duration or GPU acceptance. No Git push.

## Batch 21 completed (8 roots; 96/100)
- 096 detached equipment state could craft durable gear into canonical bag; 097 detached body credited world EXP; 098 marine water accepted as freshwater; 099 incompatible terrestrial diet consumed aquatic stock; 100 invalid offspring consumed conception roll/cooldown; 101 nonfinite energy recovery; 102 zero damage created wounds; 103 repeated hourly seep debit. Baseline bug100_batch21_before.log 4/12 exit1, final bug100_batch21_after.log 13/13 exit0. Real native gear transaction, native adult pair, generated food/water; isolated controlled saline classification and invalid primitive inputs. Seep hourly stamp is backward-compatible optional field, validated.

## Batch 22 completed (4 roots; 100/100)
- 104 cave aquatic intake double-counted residue; 105 fixed 4-unit nutrition ignored actual plankton/benthos value; 106 impossible saved river inflow/outflow accepted; 107 temporary ice permanently prevented waterway link discovery. Baseline bug100_batch22_before.log 7/11 exit1, final bug100_batch22_after.log 11/11 exit0. Native region 0,6, actual hourly biomass transfer, controlled freeze/thaw and legal submerged fixture. Shared surface nutrition and one residue transaction; shared flow constants; bounded daily link retry with no duplicate links. No formal saves touched. Candidate 095 still excluded for missing natural dual-basin fixture, not counted. 100 distinct confirmed roots, not claim of bug-free game.

## Final closure (2026-12-10 19:50 machine time)
- Batch21 and batch22 reruns on final reproduction-catalog fix: 13/13 and 11/11, exit0. Dormant reproduction no longer requires an instantiated individual; native immutable species catalog shared. Ordinary drinking positive fixture uses real fresh-water region 0,6 instead of marine basin; seawater rejection retained. Reproduction 15/15 (2 distant and 2 local eggs), unified intake 21/21, special debit 7/7, human settlement 27/27, cave intake 18/18, cave remains 49/49, combat experience 7/7. Across final targeted and related regression checkpoints: 168/168, nine passing runs; not a full-suite single-revision certification. 12 additional independently confirmed roots, cumulative target 100/100. No formal save edits, Git push, GPU or 100-day/10x certification. Candidate 095 excluded, not counted.
