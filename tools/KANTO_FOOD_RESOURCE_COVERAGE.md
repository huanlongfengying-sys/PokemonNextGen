# Kanto food resource coverage audit

Current source audit, 2026-12-06. Registry routes are checked against `caterpie_world.gd`, `ecology_meat.gd`, `ecology_entities.gd`, and `ecology_habitats049.gd`; this table does not assert a completed natural cycle. Native Pokédex entries are ecological hints, not guaranteed edible sources. Attempt 3 native QA has 665 checks and 14 route failures. Rooted and submerged plant regrowth now debits existing soil fertility; water hunt approach exists but natural capture and stock balance remain unverified. See the attempt 3 source audit for exact failures and pending evidence.

| Species | Native hint | Body / medium | Declared food | Existing owner and ingestion | Gap |
|---|---|---|---|---|---|
| CATERPIE | 或许是想要尽快长大，它的食欲非常旺 盛，每天能吃掉１００片叶子。 | worm/air | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| METAPOD | 壳里面是黏糊糊的液体。为了准备迎接 进化，正在不断地更新体内的细胞。 | fixed/air | stored reserve | individual.reserve; pupal tick | reserve origin and mass audit pending |
| BUTTERFREE | 翅膀上覆盖着的鳞粉有剧毒。如果发现 有鸟宝可梦要袭击绿毛虫，就会撒出鳞 粉将它赶跑。 | winged/air | flower | world flower stock; food contact | natural reach, stock renewal, long run unverified |
| PIDGEY | 因为方向感非常好，所以无论离自己的 巢穴多远，都能毫不迷路地飞回来。 | bird/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| PIDGEOTTO | 会飞在空中巡视自己广阔的领地。要是 有谁胆敢侵犯它的领地，它就会毫不留 情地用利爪狠狠惩治一番。 | bird/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| PIDGEOT | 有着靓丽羽毛的宝可梦。有很多训练家 因拜倒在它美丽的头羽下而来培育大比 鸟。 | bird/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| RATTATA | 门牙会终生生长。但要是长得太长，就 会因无法进食而饿死。 | quadruped/air | scavenger meat | Meat UID lots; local scavenging | aquatic UID carrion route added; water hunting and natural reach unverified |
| RATICATE | 据说会用后脚上小小的蹼泅水渡海，穿 越岛屿来躲避敌人的追击。 | quadruped/air | scavenger meat | Meat UID lots; local scavenging | aquatic UID carrion route added; water hunting and natural reach unverified |
| WEEDLE | 有着非常灵敏的嗅觉。能用大大的红鼻 子闻出自己喜欢吃和不喜欢吃的叶子。 | worm/air | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| KAKUNA | 虽然挂在树上几乎一动不动，但体内却 在为进化而忙碌地准备着。那证据就是 它的身体会变得很热。 | fixed/air | stored reserve | individual.reserve; pupal tick | reserve origin and mass audit pending |
| BEEDRILL | 大针蜂的领地意识非常强，所以为了安 全起见，不要接近它的住处。它一生气 ，就会群起而攻之。 | winged/air | flower | world flower stock; food contact | natural reach, stock renewal, long run unverified |
| PIKACHU | 有积存电力的特质。在皮卡丘群居的森 林里会落雷不断，十分危险。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| SPEAROW | 生性鲁莽，只要是为了保护自己的领地 ，即便对手是大型宝可梦，也仍会冲向 对手。 | bird/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| FEAROW | 在大嘴雀的领地上拿着食物走动可是相 当危险的。食物转眼间就会被抢走。 | bird/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| BULBASAUR | 经常可见它在太阳下睡午觉的样子。在 沐浴了充足的阳光之后，它背上的种子 就会成长茁壮。 | quadruped/air | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| IVYSAUR | 下盘为了支撑背上的花苞而变得强韧。 当待在太阳底下一动也不动的时间变长 ，就表示大朵的花即将盛开。 | quadruped/air | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| VENUSAUR | 据说充足的营养和阳光会让花朵的颜色 变得更加鲜艳。花朵散发的香气能够疗 愈人心。 | quadruped/air | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| CHARMANDER | 尾巴上的火焰代表它的心情。开心时火 焰会摇曳晃动，生气时火焰则会猛烈燃 烧。 | biped/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| CHARMELEON | 会用锐利的爪子无情地打倒对手。遇到 强敌时会兴奋起来，尾巴上会燃起蓝白 色的火焰。 | biped/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| CHARIZARD | 会在空中四处飞翔寻找强大的对手。在 面对比自己弱小的对手时，它不会吐出 那可熔化一切的高温火焰。 | winged/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| SQUIRTLE | 甲壳的作用不仅仅是用来保护自己。它 圆润的外形和表面的沟槽会减小水的阻 力，使它能快速地游动。 | biped/both | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| WARTORTLE | 长满蓬松毛发的大尾巴的颜色，会随着 年龄的增长而越变越深。甲壳上的伤痕 是强者的证明。 | biped/both | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| BLASTOISE | 甲壳上的喷射口能够精准地瞄准目标。 打出的水弹可以命中５０米外的空罐子 。 | quadruped/both | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| EKANS | 甚至可以通过让颚脱位来吞食比自己更 大的猎物。进食后就会蜷缩起身体进行 休息。 | serpent/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| ARBOK | 用腹部的花纹让对手畏缩后，就会快速 地用身体勒住对手，并等着对手的心跳 停止。 | serpent/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| RAICHU | 随着电力在体内的积聚，它会越发地具 有攻击性。也有说法讲到其实电力就是 它的压力。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| SANDSHREW | 栖息在雨量稀少的土地上。遇到危险就 会蜷缩起身体，并以此来保护自己柔弱 的腹部。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| SANDSLASH | 爪子和角经常会折断。折断的爪子和角 会被制作成用来耕作土地的用具。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| NIDORANfE | 人们认为它是为了保护自己娇小的身体 才长出了越来越强的毒针。生气后就会 从角尖放出剧毒。 | quadruped/air | grass | Entities grass stock; body contact | natural reach, stock renewal, long run unverified |
| NIDORINA | 和伙伴以及家人在一起的时候，为了避 免伤及彼此会把刺收起来。离开伙伴后 ，好像就会变得不安起来。 | quadruped/air | grass | Entities grass stock; body contact | natural reach, stock renewal, long run unverified |
| NIDOQUEEN | 擅长利用长满坚硬鳞片的身体将对手撞 得弹飞起来的攻击。在保护幼崽的时候 最为强大。 | biped/air | grass | Entities grass stock; body contact | natural reach, stock renewal, long run unverified |
| NIDORANmA | 牵动耳朵的肌肉十分发达，可以随意将 耳朵转动至任何方向。是无论多小的声 音也不会听漏的宝可梦。 | quadruped/air | grass | Entities grass stock; body contact | natural reach, stock renewal, long run unverified |
| NIDORINO | 有着比钻石还要坚硬的角。感觉到敌人 的气息时，背上的刺就会一起竖起来全 力迎敌。 | quadruped/air | grass | Entities grass stock; body contact | natural reach, stock renewal, long run unverified |
| NIDOKING | 粗尾巴的挥击有着能将坚固铁塔都折断 的惊人破坏力。一旦陷入狂暴就拿它没 办法了。 | biped/air | grass | Entities grass stock; body contact | natural reach, stock renewal, long run unverified |
| CLEFAIRY | 在满月的夜晚会精力十足地玩耍。破晓 时分，玩累了的皮皮们就会返回安静的 深山里和伙伴们依偎在一起睡觉 。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| CLEFABLE | 会用翅膀像飞一样跳着走。就算要在水 面上行走也没问题。会在寂静的月夜漫 步湖上。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| VULPIX | 会操纵火球捕捉猎物。如果从小就开始 培育的话，它就会像小狗宝可梦那样亲 近人哦。 | quadruped/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| NINETALES | 非常聪明的宝可梦。能从口中吐出摇曳 的火焰来使猎物进入催眠状态，继而展 开袭击。 | quadruped/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| JIGGLYPUFF | 把肚子鼓得大大的，唱出神奇的旋律。 听到后就会马上昏昏欲睡。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| WIGGLYTUFF | 富有弹性的身体和细腻的毛皮很受人们 的喜爱。抱着它睡会感觉很惬意。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| ZUBAT | 白天在洞穴里睡觉。因为没有眼睛，所 以用超音波一边探测周围，一边飞行。 | winged/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| GOLBAT | 粗粗的牙齿像吸管一样，中间是空的， 因而意想不到的脆弱。是为了吸血而特 别进化的。 | winged/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| ODDISH | 白天会把身体埋进地里，并用全身吸收 土壤中的营养。据说土壤越肥沃，叶子 就会变得越有光泽。 | biped/air | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| GLOOM | 感到危险的时候，雌蕊放出的臭味会变 得更加强烈，但心平气和的时候就不会 放出臭味。 | biped/air | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| VILEPLUME | 会用世界上最大的花瓣引诱猎物靠近， 然后将毒花粉撒在它的身上。等猎物不 能动后，就会将它抓起来吃掉。 | biped/air | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| PARAS | 即使不停地吃，获取的营养也几乎都会 被背上生长的蘑菇夺走。 | quadruped/air | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| PARASECT | 底下的虫子基本上死了，真正的本体是 背上的蘑菇。如果蘑菇掉下来，它就不 会动了。 | quadruped/air | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| VENONAT | 据说为了保护自己，变得全身长满了坚 硬细小的体毛。有着不会放跑任何小猎 物的眼睛。 | biped/air | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| VENOMOTH | 具有夜行性，会在夜间开始活动。喜欢 捕食被路灯灯光吸引而聚集在一起的小 虫子。 | winged/air | flower | world flower stock; food contact | natural reach, stock renewal, long run unverified |
| DIGLETT | 会在地下挖掘隧道移动。由于讨厌光线 ，所以会在太阳落山后来到地上。 | worm/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| DUGTRIO | 三胞胎的感情一直很好，但在极少数情 况下，也会为哪个脑袋先进食而激烈争 吵。 | worm/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| MEOWTH | 非常喜欢硬币。只要给它硬币就能轻易 和它亲近，但因为它性情多变，所以不 怎么靠得住哦。 | quadruped/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| PERSIAN | 很受有钱人喜爱的宝可梦。有时会遭到 那些打它额头宝石主意的猎人们袭击。 | quadruped/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| PSYDUCK | 使用念力会头痛，所以平时会尽量不做 任何事，就在发呆中度过。 | biped/both | carnivore meat | Meat UID lots; local scavenging | land UID carrion and size-limited hunt wired; water contact unverified |
| GOLDUCK | 即便是游得很快的鱼宝可梦，它也能用 定身法定住其行动，并轻易地进行捕捉 。 | biped/both | carnivore meat | Meat UID lots; local scavenging | land UID carrion and size-limited hunt wired; water contact unverified |
| MANKEY | 该宝可梦会因一点小事而立刻动怒。由 于不会积累压力，所以能活相当长的时 间。 | biped/air | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| PRIMEAPE | 它不会原谅激怒它的人或宝可梦，会持 续地追击对方。就算把对方揍得无法动 弹也依然不会原谅对方。 | biped/air | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| GROWLITHE | 熟悉后便会与人亲近，但野生的卡蒂狗 会和岩狗狗就领地而展开激烈的争夺。 | quadruped/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| ARCANINE | 把体内熊熊燃烧的火焰作为能量在大地 奔驰。留下了大量的传说。 | quadruped/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| POLIWAG | 虽然危险，却向往登上陆地。因为它还 只能晃晃悠悠地走路，所以被敌人发现 后会慌忙逃入水中。 | aquatic/water | grass | Habitat aquatic stock; water contact | natural reach, stock renewal, long run unverified |
| POLIWHIRL | 虽然已经能在陆地上生活，但还是栖息 在有大量鱼宝可梦可捕食的水中。 | biped/both | grass | Habitat aquatic stock; water contact | natural reach, stock renewal, long run unverified |
| POLIWRATH | 虽然在水宝可梦中是属于游泳健将那一 类的，但平时却生活在陆地上。 | biped/both | grass | Habitat aquatic stock; water contact | natural reach, stock renewal, long run unverified |
| ABRA | １天中有１８个小时在睡觉。即使睡着 ，也能用瞬间移动在树上移动，采树果 吃。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| KADABRA | 虽然有着强大的精神力，但如果没有拿 着银汤匙，精神力量就会减半。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| ALAKAZAM | 手中的汤匙是胡地用超能力生成的。每 把汤匙都是这世上独一无二的。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| MACHOP | 非常喜欢锻炼。盯着自己每天不断增大 的肌肉，愈加勤奋地锻炼。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| MACHOKE | 如果遇到了真正的强敌，就会解开腰上 的力量限制腰带，并使出全力。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| MACHAMP | 使出百万吨级的拳击，将阻挡的敌人击 飞到地平线的另一端。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| BELLSPROUT | 无论多强的攻击，都可以通过弯曲纤细 柔软的身体来回避。会从嘴里吐出连铁 都能溶化的液体。 | biped/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| WEEPINBELL | 到了晚上就会用尾钩挂在树枝上睡觉。 如果睡相不好，早上就会掉到地上哦。 | floating/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| VICTREEBEL | 会让长在脑袋上的藤蔓像小生物一样动 来动去引诱猎物。等猎物接近时就会张 开大嘴一口吞掉。 | floating/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| TENTACOOL | 在沙滩等地方晒干后，依然能存活的情 况也有很多。泡在水里的话就会湿润复 活。 | aquatic/water | carnivore meat | Meat UID lots; local scavenging | aquatic UID carrion route added; water hunting and natural reach unverified |
| TENTACRUEL | 从红色珠子中发出超音波使猎物变得虚 弱后，就会用８０根触手缠住对手。 | aquatic/water | carnivore meat | Meat UID lots; local scavenging | aquatic UID carrion route added; water hunting and natural reach unverified |
| GEODUDE | 活了很久的小拳石在身上的角被磨平后 会变得圆滚滚的。性格也非常的冷静平 稳。 | floating/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| GRAVELER | 会爬上山崖前往山顶。到达山顶后，会 立刻沿着来时的山路滚下去。 | quadruped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| GOLEM | 它会让自己的身体爆炸，然后利用这爆 炸的力量，快速登上陡峭的山路。 | quadruped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| PONYTA | 虽然出生后立刻站起来十分不易，但在 跌倒中追赶双亲能帮助它锻炼出结实的 腰腿。 | quadruped/air | grass | Entities grass stock; body contact | natural reach, stock renewal, long run unverified |
| RAPIDASH | 虽然平时会很悠闲地在原野上到处乱跑 ，但一旦认真起来，鬃毛上的火焰便会 燃烧，会以２４０公里的时速开 始奔跑。 | quadruped/air | grass | Entities grass stock; body contact | natural reach, stock renewal, long run unverified |
| SLOWPOKE | 有传说讲呆呆兽打哈欠就会下雨，所以 据说有些地方会供奉呆呆兽。 | quadruped/both | carnivore meat | Meat UID lots; local scavenging | land UID carrion and size-limited hunt wired; water contact unverified |
| SLOWBRO | 为了能从其尾巴上吸到更多更多的甜味 ，贪吃的大舌贝把外壳变成了螺旋状的 样子。 | biped/both | carnivore meat | Meat UID lots; local scavenging | land UID carrion and size-limited hunt wired; water contact unverified |
| MAGNEMITE | 释放出电磁波，在空中飘浮。如果在吞 食电力的时候触碰它，就会全身被电得 劈里啪啦的。 | floating/air | UNDECLARED | none | no paid food/energy route; zero hunger rate |
| MAGNETON | 会发出神秘的电波，在三合一磁怪栖息 的地方，精密机器会发生故障。 | floating/air | UNDECLARED | none | no paid food/energy route; zero hunger rate |
| FARFETCHD | 手上拿着的植物茎好像有好有坏，所以 大葱鸭之间有时会为了争夺茎而彼此战 斗。 | bird/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| DODUO | ２个脑袋从来不会同时睡着。为了防止 在睡着时受到敌人袭击，所以它们会轮 流望风。 | bird/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| DODRIO | ３个脑袋朝着不同方向时，就是它在进 行警戒的证明。不小心靠近的话就会被 鸟嘴啄。 | bird/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| SEEL | 因为有着厚厚的脂肪，所以在寒冷的海 里它也毫不在意，但在温暖的海里却有 点容易疲劳。 | aquatic/both | carnivore meat | Meat UID lots; local scavenging | land UID carrion and size-limited hunt wired; water contact unverified |
| DEWGONG | 进食后会在沙滩上晒日光浴。会通过提 高体温来帮助消化。 | aquatic/both | carnivore meat | Meat UID lots; local scavenging | land UID carrion and size-limited hunt wired; water contact unverified |
| GRIMER | 诞生于海底的污泥。在干净的地方，它 就会因体内的细菌无法增长而死去。 | floating/air | UNDECLARED | none | no paid food/energy route; zero hunger rate |
| MUK | 食物变少数量也会急剧减少。为了防止 它灭绝，人们开始了制造人工污泥池。 | floating/air | UNDECLARED | none | no paid food/energy route; zero hunger rate |
| SHELLDER | 虽然留在壳里的沙子终会变成珍珠，但 会因为碍事而被它吐掉。 | aquatic/water | carnivore meat | Meat UID lots; local scavenging | aquatic UID carrion route added; water hunting and natural reach unverified |
| CLOYSTER | 拥有非常坚硬的外壳。外壳上的伤痕会 逐渐隆起，长成大大的尖刺。 | aquatic/water | carnivore meat | Meat UID lots; local scavenging | aquatic UID carrion route added; water hunting and natural reach unverified |
| GASTLY | 据说是怨念寄宿在了墓地散发出的气体 中，并最终变成了宝可梦。 | floating/air | UNDECLARED | none | no paid food/energy route; zero hunger rate |
| HAUNTER | 心情悲伤时单独夜出很危险。因为你会 被鬼斯通捉住而无法回家。 | floating/air | UNDECLARED | none | no paid food/energy route; zero hunger rate |
| GENGAR | 半夜里路灯下的影子之所以会超过自己 ，是因为耿鬼化作那影子跑了过去。 | biped/air | UNDECLARED | none | no paid food/energy route; zero hunger rate |
| ONIX | 因为脑内有磁铁，所以即使在地里挖洞 前进也不会弄错方向。年纪越大身体就 越圆润。 | serpent/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| DROWZEE | 能在娱乐设施的附近见到其身影。会偷 吃那晚孩子们所做的美梦。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| HYPNO | 是非常危险的宝可梦，但祈求良好睡眠 的人们称其为救世主。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| KRABBY | 会在沙滩上挖洞并生活在里面。在食物 稀少的沙滩上，能够看到为抢地盘而争 斗的大钳蟹们。 | aquatic/both | carnivore meat | Meat UID lots; local scavenging | land UID carrion and size-limited hunt wired; water contact unverified |
| KINGLER | 虽然巨钳蟹之间会通过挥舞巨大的钳子 来传递信号，但由于钳子太重很快就会 疲劳。 | aquatic/both | carnivore meat | Meat UID lots; local scavenging | land UID carrion and size-limited hunt wired; water contact unverified |
| VOLTORB | 最早在制造精灵球的公司被发现，以及 它的外观十分酷似精灵球，这两点之间 的联系至今还是个谜。 | floating/air | UNDECLARED | none | no paid food/energy route; zero hunger rate |
| ELECTRODE | 会吃空气中的电能。在有雷落下的日子 里，吃下过多电力的顽皮雷弹会在各处 大爆炸。 | floating/air | UNDECLARED | none | no paid food/energy route; zero hunger rate |
| EXEGGCUTE | 用心灵感应与伙伴交流。据说兼有植物 与某种别的遗传基因。 | fixed/air | UNDECLARED | none | no paid food/energy route; zero hunger rate |
| EXEGGUTOR | 会用精神力量来迎击敌人。３个脑袋会 分别放出念力，所以威力也会变成３倍 。 | quadruped/air | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| CUBONE | 头上戴着母亲的骨头，因此无法知晓其 长相和表情，只知道它一直在哭。 | biped/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| MAROWAK | 会有节奏地敲响骨头，并以此和伙伴进 行联络。节奏有着近５０种变化。 | biped/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| HITMONLEE | 会用能自由伸缩的腿施展强力踢把对手 踢倒。战斗后会去按揉疲劳的双腿。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| HITMONCHAN | 快拳郎有着不屈之心，永远不会气馁。 据说在它体内寄宿着以世界冠军为目标 的拳击手的灵魂。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| LICKITUNG | 不管是什么，都会用长舌头去舔舔看。 被舔到的部位如果放着不管就会红肿发 炎。 | biped/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| KOFFING | 刺激它的话，瓦斯的毒素就会变强，并 会从身体各处猛烈喷出。胀成一个圆圆 的球后会发生大爆炸。 | floating/air | UNDECLARED | none | no paid food/energy route; zero hunger rate |
| WEEZING | 非常喜欢腐烂的湿垃圾所产生的瓦斯。 会定居在不打扫卫生的人家中，并在夜 深人静时去垃圾箱中寻找瓦斯。 | floating/air | UNDECLARED | none | no paid food/energy route; zero hunger rate |
| RHYHORN | 大脑很小，头脑很差，跑着跑着就会忘 记是为什么而跑。好像破坏了什么东西 后，偶尔也会记起奔跑的目的。 | quadruped/air | grass | Entities grass stock; body contact | natural reach, stock renewal, long run unverified |
| RHYDON | 角能粉碎钻石原石，尾巴能一击扫塌大 楼。坚硬的皮肤连大炮也无法伤及分毫 。 | biped/air | grass | Entities grass stock; body contact | natural reach, stock renewal, long run unverified |
| CHANSEY | 经历了一段以夺取它腹部的蛋为目标的 滥捕历史后，它的数量已经变得非常稀 少。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| TANGELA | 被敌人抓住后藤蔓会一下断开。因为完 全不疼，所以它会趁那个空当逃走。第 二天就能长出新的藤蔓。 | biped/air | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| KANGASKHAN | 不能接近从袋里溜出来玩耍的孩子。因 为它的母亲就在某处守护着它。 | biped/air | grass | Entities grass stock; body contact | natural reach, stock renewal, long run unverified |
| HORSEA | 如果感到危险，就会条件反射地从嘴里 吐出漆黑的墨汁逃跑。能灵巧地摆动背 鳍游动。 | aquatic/water | carnivore meat | Meat UID lots; local scavenging | aquatic UID carrion route added; water hunting and natural reach unverified |
| SEADRA | 会通过旋转身体制造漩涡。在用强到连 渔船都会被卷入的激流让猎物变弱后， 会将其整个吞掉。 | aquatic/water | carnivore meat | Meat UID lots; local scavenging | aquatic UID carrion route added; water hunting and natural reach unverified |
| GOLDEEN | 虽然漂亮的尾鳍是其特征，但角金鱼之 间好像会比谁的角更粗更尖锐。 | aquatic/water | grass | Habitat aquatic stock; water contact | natural reach, stock renewal, long run unverified |
| SEAKING | 头上的角会像钻头一样旋转，即便是坚 硬的岩石也能一下子贯穿。雄性有着鲜 艳的颜色。 | aquatic/water | grass | Habitat aquatic stock; water contact | natural reach, stock renewal, long run unverified |
| STARYU | 不管受了多少伤也没问题。再生能力很 高，所以半天左右就会复原。 | aquatic/water | carnivore meat | Meat UID lots; local scavenging | aquatic UID carrion route added; water hunting and natural reach unverified |
| STARMIE | 发光的核心被称为海之宝石。有人将它 变成昂贵的饰品，在暗地里偷偷地买卖 。 | aquatic/water | carnivore meat | Meat UID lots; local scavenging | aquatic UID carrion route added; water hunting and natural reach unverified |
| MRMIME | 有着非凡的默剧表演实力。在你看入迷 的时候，不知不觉间就会出现一面真正 的墙壁。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| SCYTHER | ２把锋利的镰刀并不单单是武器。还能 灵活地运用它们来切割猎物，然后食用 。 | winged/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| JYNX | 会按独特的节奏扭动腰部。栖息在阿罗 拉的迷唇姐，那动作更是妙不可言。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| ELECTABUZZ | 全身都带着电。会一圈圈抡动手臂进行 充电后再出拳。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| MAGMAR | 全身都在燃烧，光是呼出的气息就带着 高温，打喷嚏时会同时喷出火焰。 | biped/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| PINSIR | 会用２只角夹住猎物，在撕碎猎物前不 会松开。无法撕碎时就会把猎物扔到天 边去。 | biped/air | tree | world tree stock; climb/contact | natural reach, stock renewal, long run unverified |
| TAUROS | 会组成一个群体生活。在群体中，谁的 角最粗最长，并伤痕累累，谁就是老大 。 | quadruped/air | grass | Entities grass stock; body contact | natural reach, stock renewal, long run unverified |
| MAGIKARP | 生命力顽强，即便在污水中也毫不在意 。生活在世界各地的水边。 | aquatic/water | grass | Habitat aquatic stock; water contact | natural reach, stock renewal, long run unverified |
| GYARADOS | 能不断地吐出破坏光线，将周围一带燃 烧殆尽。也有一些地区称其为破坏神。 | aquatic/water | carnivore meat | Meat UID lots; local scavenging | aquatic UID carrion route added; water hunting and natural reach unverified |
| LAPRAS | 重点保护过头导致数量增加太多。据说 在拉普拉斯过多的海域，鱼宝可梦的数 量已经减少了。 | aquatic/both | grass | Habitat aquatic stock; water contact | natural reach, stock renewal, long run unverified |
| DITTO | 会变身成它看到的东西。但对于不在眼 前的东西，它只能靠记忆来变身，所以 有时也会失败。 | floating/air | UNDECLARED | none | no paid food/energy route; zero hunger rate |
| EEVEE | 至今未弄清为何只有伊布携带着非常不 稳定的遗传基因。 | quadruped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| VAPOREON | 美丽的水边是其主要的栖息地。如果感 觉有外敌来袭，它就会跳入水中躲起来 。 | quadruped/both | carnivore meat | Meat UID lots; local scavenging | land UID carrion and size-limited hunt wired; water contact unverified |
| JOLTEON | 会通过体毛间的静电来增强细胞发出的 微电流，从而产生落雷。竖起来的体毛 会成为一根根带电的针。 | quadruped/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| FLAREON | 大口吸入空气就是要攻击的前兆。这意 味着１７００度的火焰即将来袭。 | quadruped/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| PORYGON | 由２０年前梦想着宇宙的科学家们创造 而成。那梦想至今仍未实现。 | floating/air | UNDECLARED | none | no paid food/energy route; zero hunger rate |
| OMANYTE | 从古代的化石复原而来。在很久以前还 是海洋的地方能发掘出它的贝壳化石。 | aquatic/water | carnivore meat | Meat UID lots; local scavenging | aquatic UID carrion route added; water hunting and natural reach unverified |
| OMASTAR | 用触手缠住猎物并让其无法动弹后，就 会用锋利的牙齿使出致命一击。 | aquatic/water | carnivore meat | Meat UID lots; local scavenging | aquatic UID carrion route added; water hunting and natural reach unverified |
| KABUTO | 除某些极少数地方外，该宝可梦已基本 灭绝。会用坚硬的外壳保护身体。 | aquatic/both | carnivore meat | Meat UID lots; local scavenging | land UID carrion and size-limited hunt wired; water contact unverified |
| KABUTOPS | 能以大约２９节的速度游动。快速接近 猎物后，会用镰刀撕裂猎物并给予其致 命一击。 | biped/both | carnivore meat | Meat UID lots; local scavenging | land UID carrion and size-limited hunt wired; water contact unverified |
| AERODACTYL | 由琥珀中残留的遗传基因复原而来。性 情比想像的还要粗暴，甚至还出现了牺 牲者。 | winged/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |
| SNORLAX | 平时不是吃就是睡，但如果因某些事而 认真起来的话，好像就会发挥出惊人的 力量。 | biped/air | seed | world seed stock; food contact | natural reach, stock renewal, long run unverified |
| DRATINI | 以接近每天一次的频率反覆蜕皮并长大  。刚蜕完皮的皮肤很娇嫩。 | serpent/both | carnivore meat | Meat UID lots; local scavenging | land UID carrion and size-limited hunt wired; water contact unverified |
| DRAGONAIR | 人们相信它能操纵天气，所以在哈克龙 栖息的湖里，供品总是源源不断。 | serpent/both | carnivore meat | Meat UID lots; local scavenging | land UID carrion and size-limited hunt wired; water contact unverified |
| DRAGONITE | 即便是狂风暴雨的海上，它也能波澜不 惊地飞过。目睹过它那身姿的船长称其 为大海的化身。 | winged/air | carnivore meat | Meat UID lots; local scavenging | shared paid ground hunt wired; natural reach, hit and death unverified |

Five retired legends excluded. 146 active original species listed; pending rows are deliberately not counted as complete.
