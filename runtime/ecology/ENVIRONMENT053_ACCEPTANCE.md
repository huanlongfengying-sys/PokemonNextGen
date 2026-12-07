# ENVIRONMENT-053 — habitat classes 17–24

2026-12-05 09:07:48 machine time (UTC-06:00), Godot 4.7.2. Runtime integration in ecology_habitats053.gd with existing resource, soil, motor, caves, rodents, defense, material and presentation owners. Fixed-seed test world: litter 5, humus 5, mud 4, sand 4, bamboo 5, roots 5, floating 5, hollow 2. No separate clock or inventory. Large Kanto test profile excluded pending map-specific integration.

Verified final runs:
- tools/qa_environment053.gd: 45/45, exit 0, .environment-053/qa_final.log. Stock ledger, one-time install, forged-state rejection, leaf-to-humus-to-fertility, root water transfer, mud/sand bath/drag, trampling, bamboo actual climb and material packet, hollow entry/rest/exit, floating actual swim contact, save/reload.
- tools/qa_formal_environment053.gd: 43/43, exit 0, .environment-053/qa_formal_environment053_final.log. Copied original formal journal to isolated QA journal; all 8 actual formal map resources, visible sprite nodes, source hashes/dimensions, Chinese inspection, isolated save and restart. Exact habitat inspection now wins over nearby cave portal for non-hollow habitats.
- tools/qa_environment039_adversarial.gd: 7/7, exit 0, .environment-053/qa_environment039_adversarial_final.log. Water placement whitelist includes floating; forged submerged tree still rejected.
- tools/qa_environment052.gd: 17/17, exit 0, .environment-053/qa_environment052_final.log.

Assets: seven native local tileset crops and one Sevarihk Bamboo Tiles crop (CC BY 4.0, attribution in third_party/BAMBOO_SEVARIHK_CC_BY_4.txt), exact provenance in data/environment053_manifest.json. No hand-drawn assets. Existing donor-derived reachability and plant nutrient algorithms reused from ENV052; no claim of a new imported complete habitat framework.

Limits: headless formal sprite verification, not GPU visual acceptance. Existing raw image loading export warnings remain. Root structural support and underground browsing, sand digging, litter concealment, temporary floating rest, hollow breeding/storage connections are implemented but not separately end-to-end verified in the 45-test suite. Thermal physiology, visible footprint artwork, underwater concealment and long-duration natural population calibration are not completed. Stock, placement and recovery coefficients provisional. No public push, production save not written by QA. Backups and run logs under .environment-053.
