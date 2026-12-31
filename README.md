# 万象星球 3.0

运行 `build/LivingPlanet.exe` 直接游玩。操作见 [玩法说明](build/玩法说明.txt)。双击 `打开Godot工程.cmd` 启动工作区内的 Godot 4.8 标准版。工程位于 `game/project.godot`，使用 GDScript 和 Compatibility 渲染器。

## 从散居到建国

选「宜居大陆」、种子 42、标准地图、自由居民 96 人。进入世界后点击左上角「跟随一人」。按 N 查看各国档案，B、V 切换国界和外交连线，L 查看历史。「无人荒野」配合 7 键移民可以自己做聚居实验。

- 开局在不同的宜居区散布独立个体，国籍均为 -1。每人携带口粮、饱腹度和定居进度。聚居判定每两秒进行一次，通过空间分区查询附近的人。相距五格内、含发起者至少四人，发起者积累五格进度后，进一步检查通行路径和可到达同一处的居民口粮。合计口粮达到人均一份，才能建营并创建国家。已存在的可达城镇可招纳附近居民，受住房和人口容量约束。
- `game/civilizations.gd` 处理建国、领袖更替、文化、信仰、科研、外交、征兵、聚落易主与独立。国家与所属聚落分开计数。国家索引在消亡后保留供编年史引用。每局最多记录 2048 国。科技树现有十二项技术。单国自然繁衍上限 92 人，征服后可突破。
- 设计参考了[《世界盒子》官方更新日志](https://www.superworldbox.com/changelog)里有关游民加入聚落、人口容量与开拓选址的描述。上述阈值、数值平衡和演化算法为本工程自行设计。

## 海洋

按 F 查看航海志、按国家筛选、定位港口或跟随船只。跟船时 V 键显示船的实际航线。全球视角下，外交弧线表示国家间的关系。

- `game/seachart.gd` 用扫描线与并查集标记连通陆块。水域搜索使用四邻接并允许横跨经度接缝。每个固定步最多扩展 1400 个水域节点。新开港口优先获取近海海图，随后轮流延伸航程。保存时保留搜索队列和前驱。
- `game/maritime.gd` 维护造港、船坞、测绘、已探索目的地、乘员名单和货舱。船员保留居民 ID，步行到码头后才出航。探索船靠岸后记录海岸。商船返航入库，移民船建立聚落，战船将士兵交还陆战系统。跨陆块数据单独计数，可与沿同一大陆海岸的航行区分。船只之间暂时不交战。
- 港口最多同时派出一艘船。近岸、航海、远洋阶段的最大水路长度依次为 23、48、78 至 170 格，最后一档取决于地图大小。受地形或科技所限，两个国家可能始终没有接触。
- `game/models.gd` 及 `game/art/` 的码头、帆船、商船、移民船和战船均由网格组件构建，使用船东国配色。镜头拉远后由地图符号及国界表达局势。

## 容量与更新策略

| 地图 | 开局最多 | 自然增长上限 |
| --- | ---: | ---: |
| 128 × 64 | 384 | 640 |
| 256 × 128 | 768 | 1600 |
| 512 × 256 | 1536 | 4800 |
| 1024 × 512 | 4096 | 12000 |

- 国家维护居民索引，地表按区域索引游民、聚落与林木。固定时间步轮流更新居民、国家、政治与海港。每个居民仍有独立记录。地块归属与国界贴图根据受影响区域更新。
- 高密度区域优先绘制被跟随的人物和重要岗位，按视距简化模型或抽样显示。高人口时每帧执行的模拟步数有限，实际倍率可能低于设定值。
- `game/main.gd` 可读 1.0、2.0 和 3.0 存档。存档使用单槽。新版保存后需使用新版程序继续游玩。

## 世界生成与模拟

- `game/creator.gd` 管理世界参数、预设和种子。`main.gd` 在工作线程生成数据，保留最后一组参数，主线程构建地形。开始游戏时沿用预览中的数据。
- `game/geography.gd` 在球面方向向量上采样三维噪声和褶皱带。海平面由每格的实际面积权重决定。以海岸为起点进行优先级洪泛，填平洼地至溢流高度。按纬度、海拔、风带、水汽和地形估计温度和湿度。逆排水顺序累加径流，达到阈值后绘制河道。这里模拟地理规律的大致效果，不做真实板块演化或三维水动力计算。
- `game/sim.gd` 维护 0.1 秒固定步长、可达性搜索、资源与建设任务、繁衍、捕食、事件和存档。粮食和木材在国家内部共享。地图的南北边界截止到极地，经度环绕。
- `game/globe.gd` 实现经纬度和局部坐标转换。世界宽度可选 128、256、512 和 1024 格，高度为宽度的一半。`relief.gd` 在工作线程分块构建球面数据，`island.gd` 负责上传网格，`province.gdshader` 负责国界着色。地貌编辑只更新变化区块和接壤的侧面。`models.gd` 与 `game/art/` 负责批量绘制、增量更新、近远景树木与岩石模型和角色动作。镜头精度不会改变模拟结果。
- `game/orbit.gd` 控制球面镜头。`game/hud.gd`、`atlas.gd`、`panels.gd`、`game/ui/` 负责游戏内交互和统计。`qa/score.py` 从零合成背景音乐与音效。运行游戏无需 Python。

## 在工作区重新导出

```powershell
$godot = ".\engine\Godot_v4.8-stable_win64_console.exe"
& $godot --headless --path game --import
& $godot --headless --path game --export-release "Windows Desktop" ../build/LivingPlanet.exe
```

Windows 64 位模板放在 `engine/templates`。导出预设使用相对于工程目录的路径。转移完整工程时保留目录结构。

## 检查

```powershell
$godot = ".\engine\Godot_v4.8-stable_win64_console.exe"
& $godot --headless --path game --script ../qa/settlement_rules.gd
& $godot --headless --path game --script ../qa/politics_test.gd
& $godot --headless --path game --script ../qa/sea_lanes.gd
& $godot --headless --path game --script ../qa/voyages.gd
& $godot --headless --path game --script ../qa/scale_v3_save.gd
& $godot --path game --script ../qa/earth_check.gd
& $godot --path game --script ../qa/fleet_ui_verify.gd
& $godot --path game --script ../qa/expeditions.gd
& $godot --path game --script ../qa/ocean_scale.gd
```

`sea_lanes.gd` 在可控的双岛环境核对航线、交易账目、移民身份、登陆与地形中断。`voyages.gd` 使用种子 42 的标准世界，96 名自由居民自然演化 700 秒，定期检查航线与乘员。`ocean_scale.gd` 使用种子 53201 的巨型地图，初始 4096 名自由居民，从零国家开始，记录满载时的帧率、模拟倍率及存档一致性。后四个测试使用独立的临时存档与图形窗口，截图保存在 qa 目录。
