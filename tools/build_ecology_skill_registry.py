"""Build shared skill registry from exact old game records + pinned MIT Showdown.

A donor tag alone is not enough. Only simple single-target damage and exact
supported native secondaries are accepted. No complex callbacks are evaluated.
Original hand-tuned physical programs remain authoritative overrides.
"""
from pathlib import Path
import hashlib, json, re
root=Path(__file__).resolve().parents[1]
donor=root.parent/'ecology_donors_20261203/nonranged_skill_20261204/smogon__pokemon-showdown/data__moves.ts'
assert hashlib.sha256(donor.read_bytes()).hexdigest()=='2f65fb16bc8431e14c6032149ae8790b8926562b44eda6cc47a9feee7a922fa2'
data=root/'runtime/ecology/data'
base=json.loads((data/'native_skill_overrides.json').read_text(encoding='utf8'))
def decode(v):
    if isinstance(v,list): return [decode(x) for x in v]
    if isinstance(v,dict):
        if '$symbol' in v:return v['$symbol']
        if '$hash' in v:return {str(decode(k)):decode(x) for k,x in v['$hash']}
        return {k:decode(x) for k,x in v.items()}
    return v
native={decode(v['id']):decode(v) for _,v in json.loads((root/'imported_database_v2/database/moves.dat.json').read_text(encoding='utf8'))['data']['$hash'] if isinstance(v,dict) and 'id' in v}
effects=json.loads(re.search(r'^const EFFECTS=(.*)$',(root/'runtime/ecology/ecology_showdown_effect_data.gd').read_text(encoding='utf8'),re.M)[1])
allowed={'FlinchTarget':'flinch','ConfuseTarget':'confusion','LowerTargetSpDef1':'special_defense','LowerTargetSpAtk1':'special_attack','LowerTargetAttack1':'attack','LowerTargetDefense1':'defense','LowerTargetSpeed1':'speed','PoisonTarget':'status:psn','BurnTarget':'status:brn','ParalyzeTarget':'status:par','FreezeTarget':'status:frz'}
generated={}
reflectable=[]
boosts={'CAPABILITY_BOOST':{'ATTACK':1},'HARDEN':{'DEFENSE':1},'IRONDEFENSE':{'DEFENSE':2},'AGILITY':{'SPEED':2},'SWORDSDANCE':{'ATTACK':2},'CALMMIND':{'SPECIAL_ATTACK':1,'SPECIAL_DEFENSE':1},'NASTYPLOT':{'SPECIAL_ATTACK':2},'BULKUP':{'ATTACK':1,'DEFENSE':1}}
status_contact=['POISONPOWDER','SLEEPPOWDER','STUNSPORE']
boost_types={k:('NORMAL' if k=='CAPABILITY_BOOST' else native[k]['type']) for k in boosts}
debuffs={}
areas={'EARTHQUAKE':{'type':'GROUND','radius':96.0},'DISCHARGE':{'type':'ELECTRIC','radius':80.0}}
combos={'DOUBLEHIT':2,'FURYSWIPES':3,'FURYATTACK':3}
vital_exchange={}
power_rules={}
crit_rates={}
extra_secondaries={}
status_rules={}
field_rules={}
action_rules={}
aim_rules={}
self_costs={}
self_cost_kinds={"UserFaintsExplosive":"release","UserFaintsFixedDamageUserHP":"contact","UserFaintsLowerTargetAtkSpAtk2":"contact","CrashDamageIfFailsConfuseTarget":"crash","CrashDamageIfFailsUnusableInGravity":"crash"}
action_kinds={"TwoTurnAttackInvulnerableInSky":"medium","TwoTurnAttackInvulnerableInSkyParalyzeTarget":"medium","TwoTurnAttackInvulnerableUnderground":"medium","TwoTurnAttackInvulnerableUnderwater":"medium","FlinchTargetFailsIfUserNotAsleep":"asleep","TwoTurnAttackChargeRaiseUserDefense1":"charge_defense","ThrowUserItemAtTarget":"fling","OHKO":"ohko","OHKOHitsUndergroundTarget":"ohko","OHKOIce":"ohko_ice","FlinchTargetFailsIfNotUserFirstTurn":"first","FailsIfTargetActed":"foe_attack","FailsIfUserDamagedThisTurn":"unhurt_windup","FailsIfUserHasUnusedMove":"all_used","FailsIfUserNotConsumedBerry":"berry","TwoTurnAttackOneTurnInSun":"solar","TwoTurnAttackFlinchTarget":"charge"}
field_kinds={'StartSunWeather':('weather','sun'),'StartRainWeather':('weather','rain'),'StartSandstormWeather':('weather','sand'),'StartHailWeather':('weather','hail'),'StartGrassyTerrain':('terrain','grass'),'StartWeakenSpecialDamageAgainstUserSide':('screen','special'),'StartWeakenPhysicalDamageAgainstUserSide':('screen','physical'),'StartSwapAllBattlersBaseDefensiveStats':('room','wonder')}
field_kinds.update(SwitchOutUserPassOnEffects=('instant','switch_pass'),UserFaintsHealAndCureReplacement=('instant','switch_heal'))
field_kinds.update(SetAttackerMovePPTo0IfUserFaints=('self','grudge'),DoubleMoneyGainedFromBattle=('side','happy_hour'))
field_kinds.update(UserMakeSubstitute=('self','substitute'))
field_kinds.update(StartGravity=('gravity','gravity'),StartUserAirborne=('self','magnet_rise'))
field_kinds.update(BounceBackProblemCausingStatusMoves=('self','magic_coat'))
field_kinds.update(AddSpikesToFoeSide=('hazard','spikes'),AddStealthRocksToFoeSide=('hazard','stealth_rock'),AddToxicSpikesToFoeSide=('hazard','toxic_spikes'))
field_kinds.update(TargetActsNext=('self','accelerate_ally'),UserSwapsPositionsWithAlly=('instant','swap_positions'))
field_kinds.update(SetUserTypesToUserMoveType=('instant','conversion'),SetUserTypesToResistLastAttack=('instant','conversion'))
field_kinds.update(RedirectAllMovesToUser=('self','lure'),PowerUpAllyMove=('self','helping_hand'))
field_kinds.update(CurseTargetOrLowerUserSpd1RaiseUserAtkDef1=('self','curse'),StartPerishCountsForAllBattlers=('self','perish'),AttackerFaintsIfUserFaints=('self','destiny'))
field_kinds.update(DisableTargetMovesKnownByUser=('self','imprison'))
field_kinds.update(ProtectUserSideFromPriorityMoves=('side','quick_guard'),ProtectUserSideFromMultiTargetDamagingMoves=('side','wide_guard'))
field_kinds.update(UserAddStockpileRaiseDefSpDef1=('self','stockpile'),HealUserDependingOnUserStockpile=('instant','swallow'))
field_kinds.update(RaiseUserDefense1CurlUpUser=('self','curl'),RaiseTargetRandomStat2=('instant','acupressure'),MaxUserAttackLoseHalfOfTotalHP=('instant','belly_drum'))
field_kinds.update(EnsureNextCriticalHit=('self','laser_focus'),RaiseUserSpDef1PowerUpElectricMove=('self','charge'),UserEnduresFaintingThisTurn=('self','endure'),DoesNothingUnusableInGravity=('instant','noop'))
field_kinds.update(HealUserAndAlliesQuarterOfTotalHP=('instant','heal_side'),CureUserPartyStatus=('instant','cure_side'),RaiseTargetAttack1=('instant','howl'),RaisePlusMinusUserAndAlliesDefSpDef1=('instant','magnetic_flux'))
field_kinds.update(StartHealUserEachTurnTrapUserInBattle=('self','ingrain'))
field_kinds.update(RestoreUserConsumedItem=('instant','recycle'))
field_kinds.update(ResetAllBattlersStatStages=('instant','reset_stages'))
field_kinds.update(StartElectricTerrain=('terrain','electric'),StartUserSideImmunityToInflictedStatus=('side','safeguard'),StartUserSideImmunityToStatStageLowering=('side','mist'))
field_kinds.update(RaiseUserSpeed2LowerUserWeight=('self','autotomize'),SetUserTypesBasedOnEnvironment=('instant','conversion'))
field_kinds.update(StartUserSideDoubleSpeed=('side','tailwind'),StartHealUserEachTurn=('self','aqua_ring'),RaiseUserCriticalHitRate2=('self','focus_energy'))
motion={'TACKLE':{'windup':18,'dash':105,'recovery':27,'speed_multiplier':4.0,'launch_gap':18.0},'QUICKATTACK':{'windup':8,'dash':60,'recovery':27,'speed_multiplier':6.0,'launch_gap':32.0}}
power_kinds={'PowerHigherWithUserFasterThanTarget':'speed_ratio','PowerHigherWithTargetFasterThanUser':'inverse_speed','PowerHigherWithTargetWeight':'target_mass','PowerHigherWithUserHeavierThanTarget':'mass_ratio','PowerLowerWithUserHP':'low_hp','DoublePowerIfTargetHPLessThanHalf':'half_hp','DoublePowerIfTargetStatusProblem':'status','DoublePowerIfTargetPoisoned':'poison','UseTargetDefenseInsteadOfTargetSpDef':'physical_defense','FixedDamageUserLevel':'level','FixedDamageHalfTargetHP':'half_target_hp'}
power_kinds.update(PowerHigherWithLessPP='trump_energy',PursueSwitchingFoe='pursuit')
power_kinds.update(TypeAndPowerDependOnUserBerry='natural_gift',HitsAllFoesAndPowersUpInPsychicTerrain='expanding_force')
action_kinds.update(TypeAndPowerDependOnUserBerry='natural_gift',UserLosesFireType='burnup')
power_kinds.update(TypeIsUserSecondTypeRemoveScreens='second_type')
power_kinds.update(RemoveTargetItem='knockoff',ThrowUserItemAtTarget='fling')
power_kinds.update(PowerDependsOnUserStockpile='stockpile')
power_kinds.update(OHKO="ohko",OHKOHitsUndergroundTarget="ohko",OHKOIce="ohko_ice")
power_kinds.update(DoublePowerIfAllyFaintedLastTurn='recent_ally_ko',UsedAfterAllyRoundWithDoublePower='recent_ally_move')
power_kinds.update(UserFaintsFixedDamageUserHP='self_hp')
power_kinds.update(CannotMakeTargetFaint='nonlethal',LowerTargetHPToUserHP='equal_hp',HealUserByHalfOfDamageDoneIfTargetAsleep='asleep_only',PowerHigherWithUserPositiveStatStages='positive_stages',FreezeTargetSuperEffectiveAgainstWater='water_weakness',BindTargetDoublePowerIfTargetUnderwater='underwater')
power_kinds.update({'DoublePowerIfTargetLostHPThisTurn': 'recent_target_hit', 'DoublePowerIfUserLostHPThisTurn': 'recent_self_hit', 'DoublePowerIfTargetActed': 'recent_target_action', 'DoublePowerIfUserLastMoveFailed': 'previous_failure', 'IncreasePowerEachTimeHit': 'received_hit_count', 'PowerHigherWithConsecutiveUse': 'consecutive_self', 'PowerHigherWithConsecutiveUseOnUserSide': 'consecutive_side'})
power_kinds.update(DoublePowerIfUserStatsLoweredThisTurn='recent_lower',FailsUnlessTargetSharesTypeWithUser='shared_type',UserFaintsPowersUpInMistyTerrainExplosive='misty_blast')
self_cost_kinds['UserFaintsPowersUpInMistyTerrainExplosive']='release'
power_kinds.update(TypeAndPowerDependOnWeather='weather_type',TypeAndPowerDependOnTerrain='terrain_type',TypeDependsOnUserIVs='iv_type',CategoryDependsOnHigherDamagePoisonTarget='best_category',CategoryDependsOnHigherDamageTera='tera_normal',HigherPriorityInGrassyTerrain='grass_priority',RemoveTerrainIceSpinner='terrain_clear',RemoveTerrain='terrain_clear',DoublePowerIfTargetParalyzedCureTarget='paralysis_cure',DoublePowerIfTargetAsleepCureTarget='sleep_cure',CureTargetBurn='burn_cure')
field_kinds.update(StartNegateHeldItems=('items','magic_room'),DoesNothingCongratulations=('instant','celebrate'),DoesNothingFailsIfNoAlly=('instant','hold_hands'))
field_kinds.update(NormalMovesBecomeElectric=('ion','ion'),StartSlowerBattlersActFirst=('tempo','trick_room'))
action_kinds.update(FlinchTargetFailsIfTargetNotUsingPriorityMove='foe_priority')
power_kinds.update(DoublePowerIfUserHasNoItem='no_item',DoublePowerIfUserPoisonedBurnedParalyzed='facade',PowerHigherWithTargetHP100PowerRange='target_hp',PowerHigherWithUserHappiness='happiness',PowerLowerWithUserHappiness='unhappy',PowerHigherWithTargetPositiveStatStages='target_stages',UseUserBaseDefenseInsteadOfUserBaseAttack='body_defense',UseTargetAttackInsteadOfUserAttack='foul_play',IgnoreTargetDefSpDefEvaStatStages='ignore_defense',FixedDamage40='fixed40',FixedDamage20='fixed20',FixedDamageUserLevelRandom='random_level',DoublePowerInElectricTerrain='electric_ground',PowerHigherWithUserHP='user_hp',HitsTargetInSky='hit_sky',EffectivenessIncludesFlyingType='flying_press')
field_kinds.update(UserSwapBaseAtkDef=('instant','base_self_swap'))
field_kinds.update(CureUserBurnPoisonParalysis=('instant','refresh'),HealUserPositionNextTurn=('self','wish'),RaiseAlliesAtkDef1=('instant','coaching'),RaiseTargetSpDef1=('instant','aromatic_mist'),RaiseGroundedGrassBattlersAtkSpAtk1=('instant','rototiller'),RaiseAlliesCriticalHitRate1DragonTypes2=('side','dragon_cheer'))
field_kinds.update(StartMistyTerrain=('terrain','misty'),StartPsychicTerrain=('terrain','psychic'),StartWeakenElectricMoves=('sport_electric','mud_sport'),StartWeakenFireMoves=('sport_fire','water_sport'),StartPreventCriticalHitsAgainstUserSide=('side','lucky_chant'),StartWeakenDamageAgainstUserSideIfHail=('screen','veil'))
action_kinds.update(FailsIfNotUserFirstTurn='first',FailsIfTargetHasNoItem='target_item',TwoTurnAttackChargeRaiseUserSpAtk1='charge_special')
self_cost_kinds.update(RecoilHalfOfTotalHP='half_hp',UserLosesHalfOfTotalHP='half_hp',CrashDamageIfFails='crash')
exchange_kinds={'HealUserByHalfOfDamageDone':0.5,'RecoilThirdOfDamageDealt':-1/3,'RecoilQuarterOfDamageDealt':-0.25,'RecoilThirdOfDamageDealtBurnTarget':-1/3,'HealUserByHalfOfDamageDoneIfTargetAsleep':0.5,'HealUserByThreeQuartersOfDamageDone':0.75,'RecoilHalfOfDamageDealt':-0.5,'RecoilThirdOfDamageDealtParalyzeTarget':-1/3}
stat_names={'Attack':'ATTACK','Defense':'DEFENSE','SpAtk':'SPECIAL_ATTACK','SpDef':'SPECIAL_DEFENSE','Speed':'SPEED','Atk':'ATTACK','Def':'DEFENSE','Spd':'SPEED','Accuracy':'ACCURACY','Evasion':'EVASION','Acc':'ACCURACY','Eva':'EVASION'}
def boost_stages(code):
    m=re.fullmatch(r'RaiseUser((?:Attack|Defense|SpAtk|SpDef|Speed|Accuracy|Evasion|Atk|Def|Spd|Acc|Eva)+)([123])',code)
    if not m:return {}
    return {stat_names[x]:int(m[2]) for x in re.findall(r'Attack|Defense|SpAtk|SpDef|Speed|Accuracy|Evasion|Atk|Def|Spd|Acc|Eva',m[1])}
for key,b in re.findall(r'^\t([a-z0-9]+): \{\n(.*?)^\t\},?$',donor.read_text(encoding='utf8'),re.M|re.S):
    k=key.upper()
    if k in native and re.search(r'\breflectable: 1',b):reflectable.append(k)
    if k in base['forms'] or k not in native: continue
    r=native[k]
    func=r.get('function_code')
    stages=boost_stages(func or '')
    if r.get('category')==2 and r.get('target')=='User' and stages:
        base['forms'][k]='self_boost';base['costs'][k]=840;base['cooldowns'][k]=90
        boosts[k]=stages;boost_types[k]=r['type']
        generated[k]={'carrier':'self_boost','native_function':func,'stages':stages,'native_type':r['type']}
        continue
    if r.get('category')==2 and r.get('target') in ('NearOther','Other') and func in ('BurnTarget','PoisonTarget','ParalyzeTarget','ParalyzeTargetIfNotTypeImmune','FreezeTarget','SleepTarget'):
        base['forms'][k]='cloud' if re.search(r'\bpowder: 1',b) else 'line'
        base['costs'][k]=900;base['cooldowns'][k]=120
        status_contact.append(k)
        generated[k]={'carrier':base['forms'][k],'native_function':func,'native_type':r['type']}
        continue
    lower=re.fullmatch(r'LowerTarget(Attack|Defense|SpAtk|SpDef|Speed|Accuracy|Evasion)([12])',func or '')
    if r.get('category')==2 and r.get('target') in ('NearOther','Other') and (lower or func=='ConfuseTarget'):
        base['forms'][k]='line';base['costs'][k]=720;base['cooldowns'][k]=90
        effect=stat_names[lower[1]].lower() if lower else 'confusion'
        debuffs[k]={'effect':effect,'type':r['type'],'chance':100,'stages':int(lower[2]) if lower else 1}
        generated[k]={'carrier':'line','native_function':func,'native_type':r['type'],'secondary':debuffs[k]}
        continue
    if r.get('target')=='AllNearFoes' and r.get('category') in (0,1) and func=='None' and 1<r.get('base_damage',0)<=150:
        fields=set(re.findall(r'^\t\t([A-Za-z][A-Za-z0-9_]*)(?=:|\()',b,re.M))
        if fields-{'num','accuracy','basePower','category','name','pp','priority','flags','secondary','target','type','contestType','isNonstandard'}:continue
        if re.search(r'^\t\tsecondary:',b,re.M) and not re.search(r'^\t\tsecondary: null,',b,re.M):continue
        base['forms'][k]='area';base['costs'][k]=60*max(15,min(28,10+(int(r['base_damage'])+7)//8));base['cooldowns'][k]=120
        areas[k]={'type':r['type'],'radius':80.0}
        generated[k]={'carrier':'area','native_function':func,'native_power':r['base_damage'],'native_type':r['type']}
        continue
    if r.get('target') not in ('NearOther','Other') or r.get('category') not in (0,1) or not 1<r.get('base_damage',0)<=150:continue
    if func!='None':
        e=effects.get(k,{})
        if allowed.get(func)!=e.get('effect') or r.get('effect_chance')!=e.get('chance') or r['type']!=e.get('type'):continue
    elif re.search(r'^\t\tsecondary:',b,re.M) and not re.search(r'^\t\tsecondary: null,',b,re.M):continue
    # Strict top-level field whitelist. Unknown mechanics never become
    # "works" just because their name or flags look familiar.
    fields=set(re.findall(r'^\t\t([A-Za-z][A-Za-z0-9_]*)(?=:|\()',b,re.M))
    if fields-{'num','accuracy','basePower','category','name','pp','priority','flags','secondary','target','type','contestType','isNonstandard'}:continue
    if not re.search(r'^\t\tpriority: 0,',b,re.M):continue
    flags=re.search(r'^\t\tflags: \{([^}]+)\},',b,re.M|re.S)
    if not flags:continue
    tags=set(re.findall(r'(\w+): 1',flags[1]))
    if 'contact' in tags and 'bite' in tags and r['category']==0:shape='part_contact'; part='mouth'
    elif r['category']==0 and 'contact' in tags and func=='None':
        # Plain contact only; actual sweep/collision and stamina still own execution.
        # Vise Grip uses the existing claw actuator, not a species-specific solver.
        part='claw' if k=='VISEGRIP' or 'slicing' in tags else ''
        shape='part_contact' if part else 'body_contact'
    elif r['category']==1 and tags & {'bullet','pulse','wind'} and 'contact' not in tags:
        shape='ball' if 'bullet' in tags else 'line'; part=''
    elif 'contact' in tags and r['category']==0:
        part='hand' if 'punch' in tags else 'claw' if 'slicing' in tags else ''
        shape='part_contact' if part else 'body_contact'
    elif 'contact' not in tags:
        shape='ball' if 'bullet' in tags or r['category']==0 else 'line';part=''
    else:continue
    power=int(r['base_damage'])
    # Ecology adaptations; source power remains intact. One resource budget.
    cost=60*max(8,min(28,8+(power+7)//8))
    cooldown=max(42,min(120,30+((power+9)//10)*6))
    base['forms'][k]=shape; base['costs'][k]=cost; base['cooldowns'][k]=cooldown
    if part:base['parts'][k]=part
    generated[k]={'carrier':shape,'part':part,'source_flags':sorted(tags),'native_function':func,'native_power':power,'cost':cost,'cooldown':cooldown}
# Native function data is the authority for mechanics. Extend only exact
# supported function families; do not silently turn arbitrary callbacks
# into damage. Existing verified prices/forms remain unchanged.
catalog_moves=json.loads((data/'kanto_catalog.json').read_text(encoding='utf8'))['tables']['moves']
for k in catalog_moves:
    r=native[k]
    if k in base['forms']:continue
    func=r.get('function_code','');flags=set(r.get('flags',[]))
    category=r.get('category');target=r.get('target');power=int(r.get('base_damage',0))
    if func=='LowerTargetAttack1BypassSubstitute':
        func='LowerTargetAttack1'
    if category==2 and func=='SwitchOutTargetStatusMove':
        base['forms'][k]='line';base['costs'][k]=900;base['cooldowns'][k]=180
        debuffs[k]={'effect':'force_exit','type':r['type'],'chance':100}
        generated[k]={'carrier':'line','native_function':func,'secondary':debuffs[k]}
        continue
    restriction={'DisableTargetStatusMoves':'taunt','DisableTargetLastMoveUsed':'disable','DisableTargetUsingDifferentMove':'encore','DisableTargetUsingSameMoveConsecutively':'torment'}.get(func)
    if category==2 and target in ('NearOther','Other') and restriction:
        base['forms'][k]='line';base['costs'][k]=900;base['cooldowns'][k]=120
        debuffs[k]={'effect':'restriction','mode':restriction,'type':r['type'],'chance':100}
        generated[k]={'carrier':'line','native_function':func,'secondary':debuffs[k]}
        continue
    compound=re.fullmatch(r'RaiseTarget(Attack|SpAtk)([12])ConfuseTarget',func)
    if category==2 and target in ('NearOther','Other') and compound:
        base['forms'][k]='line';base['costs'][k]=900;base['cooldowns'][k]=120
        debuffs[k]={'effect':'stages','deltas':{stat_names[compound[1]].lower():int(compound[2])},'confusion':True,'type':r['type'],'chance':100}
        generated[k]={'carrier':'line','native_function':func,'secondary':debuffs[k]}
        continue
    if category==2 and target in ('NearOther','Other') and func in ('UserTargetSwapItems','TargetTakesUserItem'):
        base['forms'][k]='line';base['costs'][k]=900;base['cooldowns'][k]=120
        debuffs[k]={'effect':'item_swap','type':r['type'],'chance':100,'gift':func=='TargetTakesUserItem'}
        generated[k]={'carrier':'line','native_function':func,'secondary':debuffs[k]}
        continue
    projection={'SetTargetTypesToWater':('target','type_set','WATER'),'SetUserTypesToTargetTypes':('self','type_copy',''),'SetTargetAbilityToInsomnia':('target','ability_set','INSOMNIA'),'NegateTargetAbility':('target','ability_set','NONE'),'SetUserAbilityToTargetAbility':('self','ability_copy',''),'SetTargetAbilityToUserAbility':('target','ability_copy',''),'SetTargetAbilityToSimple':('target','ability_set','SIMPLE'),'UserTargetSwapAbilities':('target','ability_swap','')}.get(func)
    if category==2 and target in ('NearOther','Other') and projection:
        base['forms'][k]='line';base['costs'][k]=900;base['cooldowns'][k]=120
        debuffs[k]={'effect':'trait','recipient':projection[0],'mode':projection[1],'value':projection[2],'type':r['type'],'chance':100}
        generated[k]={'carrier':'line','native_function':func,'secondary':debuffs[k]}
        continue
    if category==2 and target in ('NearOther','Other') and func=='TrapTargetInBattle':
        base['forms'][k]='line';base['costs'][k]=900;base['cooldowns'][k]=120
        debuffs[k]={'effect':'trap','escape_only':True,'type':r['type'],'chance':100}
        generated[k]={'carrier':'line','native_function':func,'secondary':debuffs[k]}
        continue
    if category==2 and target in ('NearOther','Other') and func=='HealTargetHalfOfTotalHP':
        base['forms'][k]='line';base['costs'][k]=1500;base['cooldowns'][k]=180
        debuffs[k]={'effect':'heal_target','type':r['type'],'chance':100}
        generated[k]={'carrier':'line','native_function':func,'secondary':debuffs[k]}
        continue
    timed_target={'SleepTargetNextTurn':'drowsy','StartLeechSeedTarget':'leech','EnsureNextMoveAlwaysHits':'lockon','StartNegateTargetEvasionStatStageAndGhostImmunity':'identified_ghost','StartNegateTargetEvasionStatStageAndDarkImmunity':'identified_dark','StartTargetCannotUseItem':'embargo','StartDamageTargetEachTurnIfTargetAsleep':'nightmare','TargetActsLast':'quash','AttractTarget':'attract','RedirectAllMovesToTarget':'spotlight'}.get(func)
    if category==2 and target in ('NearOther','Other') and timed_target:
        base['forms'][k]='line';base['costs'][k]=900;base['cooldowns'][k]=120
        debuffs[k]={'effect':'target_condition','condition':timed_target,'type':r['type'],'chance':100}
        generated[k]={'carrier':'line','native_function':func,'secondary':debuffs[k]}
        continue
    base_transfer={'UserTargetAverageBaseDefSpDef':('mean',['DEFENSE','SPECIAL_DEFENSE']),'UserTargetAverageBaseAtkSpAtk':('mean',['ATTACK','SPECIAL_ATTACK']),'UserTargetSwapBaseSpeed':('swap',['SPEED'])}.get(func)
    if category==2 and target in ('NearOther','Other') and base_transfer:
        base['forms'][k]='line';base['costs'][k]=900;base['cooldowns'][k]=120
        debuffs[k]={'effect':'base_transfer','mode':base_transfer[0],'axes':base_transfer[1],'type':r['type'],'chance':100}
        generated[k]={'carrier':'line','native_function':func,'secondary':debuffs[k]}
        continue
    if category==2 and target in ('NearOther','Other') and func in ('UserTargetAverageHP','HealUserByTargetAttackLowerTargetAttack1'):
        base['forms'][k]='line';base['costs'][k]=1200;base['cooldowns'][k]=180
        debuffs[k]={'effect':'vital_share' if func=='UserTargetAverageHP' else 'strength_sap','type':r['type'],'chance':100}
        generated[k]={'carrier':'line','native_function':func,'secondary':debuffs[k]}
        continue
    transfer={'UserTargetSwapAtkSpAtkStages':('swap',['ATTACK','SPECIAL_ATTACK']),'UserTargetSwapDefSpDefStages':('swap',['DEFENSE','SPECIAL_DEFENSE']),'UserCopyTargetStatStages':('copy',list(dict.fromkeys(stat_names.values())))}.get(func)
    if category==2 and target in ('NearOther','Other') and transfer:
        base['forms'][k]='line';base['costs'][k]=900;base['cooldowns'][k]=120
        debuffs[k]={'effect':'stage_transfer','mode':transfer[0],'axes':transfer[1],'type':r['type'],'chance':100}
        generated[k]={'carrier':'line','native_function':func,'secondary':debuffs[k]}
        continue
    if category==2 and target in ('NearOther','Other') and func=='LowerPPOfTargetLastMoveBy4':
        base['forms'][k]='line';base['costs'][k]=900;base['cooldowns'][k]=120
        debuffs[k]={'effect':'spite','type':r['type'],'chance':100}
        generated[k]={'carrier':'line','native_function':func,'secondary':debuffs[k]}
        continue
    if func=='LowerTargetEvasion1RemoveSideEffects':
        base['forms'][k]='line';base['costs'][k]=900;base['cooldowns'][k]=120
        debuffs[k]={'effect':'stages','deltas':{'evasion':-1},'type':r['type'],'chance':100}
        generated[k]={'carrier':'line','native_function':func,'secondary':debuffs[k]}
        continue
    if func=='GiveUserStatusToTarget':
        base['forms'][k]='line';base['costs'][k]=900;base['cooldowns'][k]=120
        debuffs[k]={'effect':'status_transfer','type':r['type'],'chance':100}
        generated[k]={'carrier':'line','native_function':func,'secondary':debuffs[k]}
        continue
    # Reuse finite area propagation and canonical status/debuff owners.
    # Group secondary receipts share per-target settlement.
    area_power={'FlinchTargetDoublePowerIfTargetInSky':'airborne','DoublePowerIfTargetUnderwater':'underwater'}.get(func)
    self_cost=self_cost_kinds.get(func,'')
    if target in ('AllNearFoes','AllNearOthers'):
        effect_func={'LowerTargetSpeed1WeakerInGrassyTerrain':'LowerTargetSpeed1','FlinchTargetDoublePowerIfTargetInSky':'FlinchTarget','FreezeTargetAlwaysHitsInHail':'FreezeTarget'}.get(func,func)
        lower_area=re.fullmatch(r'LowerTarget(Attack|Defense|SpAtk|SpDef|Speed|Accuracy|Evasion)([12])',effect_func)
        status_area=effect_func in ('BurnTarget','PoisonTarget','FreezeTarget','ParalyzeTarget','SleepTarget')
        chance=100 if category==2 else int(r.get('effect_chance',0))
        secondary_area=({'effect':stat_names[lower_area[1]].lower(),'stages':int(lower_area[2]),'type':r['type'],'chance':chance} if lower_area else {'effect':'flinch' if effect_func=='FlinchTarget' else 'confusion','type':r['type'],'chance':chance} if effect_func in ('FlinchTarget','ConfuseTarget') else {})
        if func=='DisableTargetHealingMoves':secondary_area={'effect':'restriction','mode':'heal_block','type':r['type'],'chance':100}
        if func=='LowerTargetSpAtk2IfCanAttract':secondary_area={'effect':'stages','deltas':{'special_attack':-2},'trigger':'attract','type':r['type'],'chance':100}
        if func=='LowerPoisonedTargetAtkSpAtkSpd1':secondary_area={'effect':'stages','deltas':{'attack':-1,'special_attack':-1,'speed':-1},'trigger':'poison','type':r['type'],'chance':100}
        if func=='CorrodeTargetItem':secondary_area={'effect':'target_condition','condition':'corrode','type':r['type'],'chance':100}
        if func=='BurnTargetIfTargetStatsRaisedThisTurn':status_area=True
        effect_supported=(status_area or secondary_area) and 1<=chance<=100
        valid_damage=category in (0,1) and 1<power<=(250 if self_cost=='release' else 150) and (func in ('None','DestroyTargetBerryOrGem','DoublePowerIfTargetUnderwater','TwoTurnAttack') or effect_supported or self_cost=='release' or func in power_kinds)
        valid_status=category==2 and effect_supported
        if valid_damage or valid_status:
            base['forms'][k]='area'
            base['costs'][k]=60*max(15,min(28,10+(power+7)//8)) if valid_damage else 900
            base['cooldowns'][k]=120
            areas[k]={'type':r['type'],'radius':80.0}
            if effect_supported:areas[k]['effects']=True
            if func=='TwoTurnAttack':
                action_rules[k]='charge';motion[k]=dict(motion['TACKLE'],windup=72)
            if func=='BurnTargetIfTargetStatsRaisedThisTurn':status_rules[k]={'status':'BURN','type':r['type'],'chance':100,'trigger':'raised'}
            if func=='FreezeTargetAlwaysHitsInHail':status_rules[k]={'status':'FROZEN','type':r['type'],'chance':chance};aim_rules[k]='hail'
            if valid_status:
                if status_area:status_contact.append(k)
                else:debuffs[k]=secondary_area
            elif secondary_area:extra_secondaries[k]=secondary_area
            if self_cost:self_costs[k]=self_cost
            if area_power or func in power_kinds:power_rules[k]=area_power or power_kinds[func]
            if 'HighCriticalHitRate' in flags:crit_rates[k]=13
            generated[k]={'carrier':'area','native_function':func,'native_power':power,'native_type':r['type'],'target':target}
            continue
    # Parse signed compound stages from the function grammar, not move names.
    mixed=re.fullmatch(r'LowerUser((?:Attack|Defense|SpAtk|SpDef|Speed|Accuracy|Evasion|Atk|Def|Spd|Acc|Eva)+)([123])RaiseUser((?:Attack|Defense|SpAtk|SpDef|Speed|Accuracy|Evasion|Atk|Def|Spd|Acc|Eva)+)([123])',func)
    if category==2 and target=='User' and mixed:
        stages={stat_names[x]:-int(mixed[2]) for x in re.findall(r'Attack|Defense|SpAtk|SpDef|Speed|Accuracy|Evasion|Atk|Def|Spd|Acc|Eva',mixed[1])}
        stages.update({stat_names[x]:int(mixed[4]) for x in re.findall(r'Attack|Defense|SpAtk|SpDef|Speed|Accuracy|Evasion|Atk|Def|Spd|Acc|Eva',mixed[3])})
        base['forms'][k]='self_boost';base['costs'][k]=1200;base['cooldowns'][k]=120
        boosts[k]=stages;boost_types[k]=r['type']
        generated[k]={'carrier':'self_boost','native_function':func,'stages':stages}
        continue
    if func=='LowerTargetAtkSpAtk1SwitchOutUser':
        base['forms'][k]='line';base['costs'][k]=900;base['cooldowns'][k]=180
        debuffs[k]={'effect':'stages','deltas':{'attack':-1,'special_attack':-1},'type':r['type'],'chance':100}
        field_rules[k]={'scope':'instant','kind':'switch_hit','type':r['type']}
        generated[k]={'carrier':'line','native_function':func,'secondary':debuffs[k]}
        continue
    if category==2 and target in ('NearOther','Other') and func=='UserFaintsLowerTargetAtkSpAtk2':
        base['forms'][k]='line';base['costs'][k]=900;base['cooldowns'][k]=120
        debuffs[k]={'effect':'stages','deltas':{'attack':-2,'special_attack':-2},'type':r['type'],'chance':100}
        self_costs[k]='contact'
        generated[k]={'carrier':'line','native_function':func,'secondary':debuffs[k]}
        continue
    target_delta=re.fullmatch(r'LowerTarget((?:Attack|Defense|SpAtk|SpDef|Speed|Accuracy|Evasion|Atk|Def|Spd|Acc|Eva)+)([12])',func)
    if category==2 and target in ('NearOther','Other') and target_delta:
        deltas={stat_names[x].lower():-int(target_delta[2]) for x in re.findall(r'Attack|Defense|SpAtk|SpDef|Speed|Accuracy|Evasion|Atk|Def|Spd|Acc|Eva',target_delta[1])}
        base['forms'][k]='line';base['costs'][k]=900;base['cooldowns'][k]=90
        debuffs[k]={'effect':'stages','deltas':deltas,'type':r['type'],'chance':100}
        generated[k]={'carrier':'line','native_function':func,'secondary':debuffs[k]}
        continue
    if category==2 and target in ('NearOther','Other') and func=='BadPoisonTarget':
        base['forms'][k]='line';base['costs'][k]=900;base['cooldowns'][k]=120
        status_contact.append(k)
        generated[k]={'carrier':'line','native_function':func,'native_type':r['type']}
        continue
    if category==2 and func in ('UseLastMoveUsed','UseRandomMove','UseRandomUserMoveIfAsleep','UseLastMoveUsedByTarget','UseRandomMoveFromUserParty','UseMoveDependingOnEnvironment'):
        base['forms'][k]='copy';base['costs'][k]=540;base['cooldowns'][k]=120
        if func=='UseRandomUserMoveIfAsleep':action_rules[k]='asleep'
        generated[k]={'carrier':'copy','native_function':func}
        continue
    if func=='AttackTwoTurnsLater' and category==1:
        base['forms'][k]='self_boost';base['costs'][k]=1500;base['cooldowns'][k]=180
        field_rules[k]={'scope':'self','kind':'delayed_impact','type':r['type']}
        generated[k]={'carrier':'self_boost','native_function':func}
        continue
    if category==2 and func in field_kinds:
        scope,kind=field_kinds[func]
        if k=='SNOWSCAPE':kind='snow'
        base['forms'][k]='self_boost';base['costs'][k]=1200;base['cooldowns'][k]=90 if scope=='hazard' else 180
        field_rules[k]={'scope':scope,'kind':kind,'type':r['type']}
        generated[k]={'carrier':'self_boost','native_function':func,'field':field_rules[k]}
        continue
    if category==2 and target=='User' and func=='RaiseUserAtkSpAtk1Or2InSun':
        base['forms'][k]='self_boost';base['costs'][k]=840;base['cooldowns'][k]=90
        boosts[k]={'ATTACK':2,'SPECIAL_ATTACK':2};boost_types[k]=r['type']
        generated[k]={'carrier':'self_boost','native_function':func,'stages':boosts[k]}
        continue
    if category==2 and target=='User' and func in ('HealUserDependingOnWeather','HealUserFullyAndFallAsleep'):
        base['forms'][k]='self_heal';base['costs'][k]=1500;base['cooldowns'][k]=180
        generated[k]={'carrier':'self_heal','native_function':func,'native_type':r['type']}
        continue
    if category==2 and target=='User' and func=='ProtectUser':
        base['forms'][k]='barrier';base['costs'][k]=base['costs']['PROTECT'];base['cooldowns'][k]=base['cooldowns']['PROTECT']
        generated[k]={'carrier':'barrier','native_function':func}
        continue
    if func in ('CounterSpecialDamage','CounterDamagePlusHalf'):
        base['forms'][k]='line';base['costs'][k]=base['costs']['COUNTER'];base['cooldowns'][k]=base['cooldowns']['COUNTER']
        motion[k]=dict(motion['TACKLE'],windup=48)
        generated[k]={'carrier':'line','native_function':func,'native_type':r['type']}
        continue
    if category not in (0,1) or target not in ('NearOther','Other','RandomNearFoe') or power<1:continue
    action=action_kinds.get(func,'')
    weather_aim={'ParalyzeTargetAlwaysHitsInRainHitsTargetInSky':'rain','ConfuseTargetAlwaysHitsInRainHitsTargetInSky':'rain'}.get(func)
    if weather_aim:aim_rules[k]=weather_aim
    effect_func={'ParalyzeTargetAlwaysHitsInRainHitsTargetInSky':'ParalyzeTarget','ConfuseTargetAlwaysHitsInRainHitsTargetInSky':'ConfuseTarget','CrashDamageIfFailsConfuseTarget':'ConfuseTarget','TwoTurnAttackFlinchTarget':'FlinchTarget','TwoTurnAttackInvulnerableInSkyParalyzeTarget':'ParalyzeTarget','FlinchTargetFailsIfUserNotAsleep':'FlinchTarget'}.get(func,func)
    lower=re.fullmatch(r'LowerTarget(Attack|Defense|SpAtk|SpDef|Speed|Accuracy|Evasion)([12])',func)
    chance=int(r.get('effect_chance',0))
    fang={'BurnFlinchTarget':'BURN','FreezeFlinchTarget':'FROZEN','ParalyzeFlinchTarget':'PARALYSIS'}.get(func)
    secondary=({'effect':stat_names[lower[1]].lower(),'stages':int(lower[2]),'type':r['type'],'chance':chance} if lower else {'effect':'flinch' if effect_func=='FlinchTarget' else 'confusion','type':r['type'],'chance':chance} if effect_func in ('FlinchTarget','ConfuseTarget') else {'effect':'flinch','type':r['type'],'chance':10} if fang else {})
    if func in ('FlinchTargetFailsIfNotUserFirstTurn','FlinchTargetFailsIfTargetNotUsingPriorityMove'):secondary={'effect':'flinch','type':r['type'],'chance':100}
    user_change=re.fullmatch(r'(Raise|Lower)User((?:Attack|Defense|SpAtk|SpDef|Speed|Accuracy|Evasion|Atk|Def|Spd|Acc|Eva)+)([123])',func)
    if user_change or func=='RaiseUserMainStats1':
        deltas={stat_names[x].lower():int(user_change[3])*(1 if user_change[1]=='Raise' else -1) for x in re.findall(r'Attack|Defense|SpAtk|SpDef|Speed|Accuracy|Evasion|Atk|Def|Spd|Acc|Eva',user_change[2])} if user_change else {x.lower():1 for x in ["ATTACK","DEFENSE","SPECIAL_ATTACK","SPECIAL_DEFENSE","SPEED"]}
        secondary={'effect':'stages','recipient':'self','deltas':deltas,'type':r['type'],'chance':chance if chance>0 else 100}
    if func=='DisableTargetHealingMoves2Turns':secondary={'effect':'restriction','mode':'heal_block','type':r['type'],'chance':100}
    if func=='DisableTargetSoundMoves':secondary={'effect':'restriction','mode':'silence','type':r['type'],'chance':100}
    if func=='LowerPPOfTargetLastMoveBy3':secondary={'effect':'spite','type':r['type'],'chance':100,'pp_loss':3}
    if func=='ConfuseTargetIfTargetStatsRaisedThisTurn':secondary={'effect':'confusion','trigger':'raised','type':r['type'],'chance':100}
    if func=='RaiseUserAttack3IfTargetFaints':secondary={'effect':'stages','recipient':'self','deltas':{'attack':3},'type':r['type'],'chance':100,'trigger':'ko'}
    status={'BurnTarget':'BURN','PoisonTarget':'POISON','HitTwoTimesPoisonTarget':'POISON','FreezeTarget':'FROZEN','ParalyzeTarget':'PARALYSIS','RecoilThirdOfDamageDealtBurnTarget':'BURN','RecoilThirdOfDamageDealtParalyzeTarget':'PARALYSIS','FreezeTargetSuperEffectiveAgainstWater':'FROZEN','BadPoisonTarget':'TOXIC','CategoryDependsOnHigherDamagePoisonTarget':'POISON'}.get(effect_func)
    if func=='ParalyzeBurnOrFreezeTarget':status='TRIAD'
    if func=='HitTwoToFiveTimesRaiseUserSpd1LowerUserDef1':secondary={'effect':'stages','recipient':'self','deltas':{'speed':1,'defense':-1},'type':r['type'],'chance':100}
    if func=='RemoveUserBindingAndEntryHazards':secondary={'effect':'stages','recipient':'self','deltas':{'speed':1},'type':r['type'],'chance':100,'cleanup':True}
    if func=='SwitchOutTargetDamagingMove':secondary={'effect':'force_exit','type':r['type'],'chance':100}
    if func=='HitsTargetInSkyGroundsTarget':secondary={'effect':'target_condition','condition':'grounded','type':r['type'],'chance':100}
    if func=='UserLosesFireType':secondary={'effect':'trait','mode':'type_remove','value':'FIRE','recipient':'self','type':r['type'],'chance':100}
    if func=='ResetTargetStatStages':secondary={'effect':'reset_stages','type':r['type'],'chance':100}
    if func in ('BindTarget','BindTargetDoublePowerIfTargetUnderwater'):
        secondary={'effect':'trap','type':r['type'],'chance':100}
    if secondary and not 1<=secondary['chance']<=100:continue
    if status and not 1<=chance<=100:continue
    contact=category==0 and 'Contact' in flags
    repeat=func in ('MultiTurnAttackConfuseUserAtEnd','MultiTurnAttackPowersUpEachTurn','MultiTurnAttackPreventSleeping')
    count=5 if func=='MultiTurnAttackPowersUpEachTurn' else 3 if repeat else 2 if func in ('HitTwoTimes','HitTwoTimesPoisonTarget') else 3 if func in ('HitTwoToFiveTimes','HitTwoToFiveTimesRaiseUserSpd1LowerUserDef1','HitThreeTimesPowersUpWithEachHit') else 0
    if func not in {'None','AlwaysCriticalHit','AttackAndSkipNextTurn','UserConsumeTargetBerry','UserTakesTargetItem','RemoveScreens','RemoveProtections','AddMoneyGainedFromBattle','SwitchOutUserDamagingMove'} and func not in power_kinds and func not in exchange_kinds and not count and not secondary and not status and not action and not self_cost:continue
    # An actual anatomical actuator is required for the repeated sweep.
    part=''
    if contact:
        if func=='UserConsumeTargetBerry' and r['type']=='FLYING':part='beak'
        elif 'Biting' in flags or fang:part='mouth'
        elif 'Punching' in flags:part='hand'
        elif count and 'CHOP' in k:part='hand'
        elif 'Slicing' in flags:part='claw'
        elif self_cost=='crash':part='foot'
        elif count:part='foot' if 'KICK' in k or k=='TRIPLEAXEL' else 'hand' if 'CHOP' in k else 'body'
    shape='body_contact' if action=='medium' else ('part_contact' if part else 'body_contact') if contact else ('ball' if 'Bomb' in flags or category==0 else 'line')
    base['forms'][k]=shape
    budget=max(30,power*count if count else power)
    if func in power_kinds:budget=max(budget,75)
    base['costs'][k]=60*max(8,min(30,8+(budget+7)//8))
    base['cooldowns'][k]=max(42,min(120,30+((budget+9)//10)*6))
    if part:base['parts'][k]=part
    if func=='MultiTurnAttackPreventSleeping':field_rules[k]={'scope':'self','kind':'uproar','type':r['type']}
    if count:combos[k]=[2,3] if func=='MultiTurnAttackConfuseUserAtEnd' else [2,5] if (not contact and func=='HitTwoToFiveTimes') or k=='SCALESHOT' else count
    if secondary:extra_secondaries[k]=secondary
    if status or fang:status_rules[k]={'status':status or fang,'chance':10 if fang else chance,'type':r['type']}
    if func=='SwitchOutUserDamagingMove':field_rules[k]={'scope':'instant','kind':'switch_hit','type':r['type']}
    if func in exchange_kinds:vital_exchange[k]=exchange_kinds[func]
    if func in power_kinds:power_rules[k]=power_kinds[func]
    if func=='AlwaysCriticalHit':crit_rates[k]=100
    elif 'HighCriticalHitRate' in flags:crit_rates[k]=13
    priority=int(r.get('priority',0))
    if priority or func=='AttackAndSkipNextTurn':
        timing=dict(motion['TACKLE'])
        timing['windup']=max(4,min(48,18-10*priority))
        if priority>0 and shape=='body_contact':timing.update(dash=60,speed_multiplier=6.0,launch_gap=32.0)
        if func=='AttackAndSkipNextTurn':
            timing['recovery']=90
            base['cooldowns'][k]=240
        motion[k]=timing
    if self_cost:self_costs[k]=self_cost
    if action:
        action_rules[k]=action
        if action in ('solar','charge','charge_defense','charge_special','unhurt_windup'):motion[k]=dict(motion['TACKLE'],windup=72 if action in ('solar','charge','charge_defense','charge_special') else 60)
    generated[k]={'carrier':shape,'part':part,'native_function':func,'native_power':power,'native_priority':priority}
# Internal biological energy-release opcode. Not a native learnset entry.
base['forms']['CAPABILITY_CAST']='line'
base['costs']['CAPABILITY_CAST']=720
base['cooldowns']['CAPABILITY_CAST']=60
# Fixed execution primitives, never entries in the Pokemon move catalog.
for part in ('mouth','beak','wing','claw','tail','talon','body'):
    key='CAPABILITY_PART_'+part.upper()
    base['forms'][key]='part_contact'
    base['parts'][key]=part
    base['costs'][key]=720
    base['cooldowns'][key]=60
for key,form,cost,cooldown in [('CAPABILITY_BOOST','self_boost',540,90),('CAPABILITY_HEAL','self_heal',1500,180),('CAPABILITY_MORPH','self_morph',900,120),('CAPABILITY_SPACE','self_space',1200,120),('TELEPORT','self_space',1200,120)]:
    base['forms'][key]=form
    base['costs'][key]=cost
    base['cooldowns'][key]=cooldown
for part,cost,cooldown in [('hand',720,60),('foot',840,72)]:
    key='CAPABILITY_PART_'+part.upper()
    base['forms'][key]='part_contact';base['parts'][key]=part;base['costs'][key]=cost;base['cooldowns'][key]=cooldown
base.update(boosts=boosts,boost_types=boost_types,status_contact=status_contact,debuffs=debuffs,areas=areas,combos=combos,vital_exchange=vital_exchange,power_rules=power_rules,crit_rates=crit_rates,motion=motion,extra_secondaries=extra_secondaries,status_rules=status_rules,field_rules=field_rules,action_rules=action_rules,aim_rules=aim_rules,self_costs=self_costs,reflectable=sorted(reflectable))
out=root/'runtime/ecology/ecology_skill_registry.gd'
out.write_text('extends RefCounted\n## Generated by tools/build_ecology_skill_registry.py.\n## Showdown MIT flags and simple effects + native old-world data.\n'+''.join('const '+name.upper()+'='+json.dumps(base[name],separators=(',',':'))+'\n' for name in ('forms','costs','cooldowns','parts','boosts','boost_types','status_contact','debuffs','areas','combos','vital_exchange','power_rules','crit_rates','motion','extra_secondaries','status_rules','field_rules','action_rules','aim_rules','self_costs','reflectable')),encoding='utf8')
(data/'showdown_generated_recipes.json').write_text(json.dumps(generated,indent=2,sort_keys=True),encoding='utf8')
print('Generated',len(generated),'new executable-carrier candidates:',', '.join(sorted(generated)))
print('Total registered',len(base['forms']))
