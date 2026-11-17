# 三维猫接地与移动回归

这些工具只读 USDZ、元数据与运行日志。缓存和报告写入指定的输出目录，不修改 App 资源。Blender 5 自带的 Python 已包含 NumPy；运行独立 Python 脚本时也需要 NumPy。

## 1. 验证实际 USDZ

在仓库根目录运行：

```sh
blender --background --python-exit-code 1 --python scripts/cat_render/audit_grounded_asset.py -- \
  --output-dir /tmp/cat-grounding-audit
```

默认读取 `cat_GroundedWalk.usdz`、`grounded_cat_motion.json` 和原始 `cat_Sneak.usdz`。候选文件可用 `--asset`、`--metadata`、`--reference-asset` 覆盖。检查内容：

- 113 个整数帧及子帧的实际导出动画，与实际形态键重建结果一致。
- 支撑期间每个足底顶点在直行世界坐标下的位置、完整足掌形状、地面高度、至少两足支撑、周期闭合。
- 呼吸、加减速倾身与可选头颈先导形态键对所有足掌顶点的位移为零。
- 导出实际形态键、网格边和来源哈希，供运行日志独立重建。缓存哈希不匹配会拒绝继续，不能拿旧资产缓存证明新资产通过。

存在独立跑步时还会读取原始 `cat_Walk.usdz`（可用 `--run-reference-asset` 覆盖），检查 15 个不同姿态加闭合帧的 61 个子帧样本。`canonicalWalkFrameKeys` 与跑步姿态在所有相位共享完整足掌模板，使混合后的平移/旋转修正仍然成立。跑步允许元数据明确声明的腾空窗口；不把合理的零支撑帧判成错误悬浮，也不把每一帧最低点强行抬到地面。可传 `--baseline /path/to/previous.usdz`，逐个验证主体和辅助网格的所有旧形态键与 Basis 完全不变。

存在 `turnLeft` / `turnRight` 时，还分别检查 97 个含子帧的姿态、未旋转的共同足掌模板、名义累计根角、支撑脚世界方向和闭合端点。名义足朝向来自元数据，由运行时施加；它没有烘进新姿态的脚掌几何。子帧中心线性插值与圆弧的弦差单独报告，实际世界锁脚仍须用运行日志检查。新转身没有历史源动作，不能将它的制作姿态冒称真实猫参考动作。

## 2. 验证 RealityKit 实际权重

以 Debug 参数 `-CatGroundingAudit` 启动 App，保存包含 `groundingAudit=` 的日志。审计代码在写入组件后读回 body 的形态权重；`bodyKeyCount` 应与资产缓存自动计算的数量一致，`maxAssignedWeightError` 应为零。

```sh
python3 scripts/cat_render/check_grounded_runtime.py runtime.log \
  --cache-dir /tmp/cat-grounding-audit \
  --output /tmp/cat-grounding-runtime.json
```

工具从真实 USDZ 的每个形态增量重建整个身体，变换到运行时世界坐标。支撑足逐顶点与记录的世界锚点和落脚朝向比较，不依赖两个日志样本之间是否发生过抬脚。报告同时提供全身最低高度、形态键写入误差，以及相对于修正前形态和原始 Sneak 的网格边长变化。

通过条件是接地、完整足掌与权重完整性；边长统计用于评估变形，不能单凭一个短边的高比率判断撕裂。报告同时列出长度超过 `0.008` 源单位的边、绝对伸长量，以及既超过两倍又伸长超过 `0.02` 场景单位的边数。自然程度仍需观看实际启动、转向、停步。

步行/跑步过渡必须使用 `-CatGroundingAuditDense` 的逐物理子步组件读回，并在上述命令追加 `--require-run-coverage`。该模式要求覆盖纯跑、计划腾空、双向转接和相邻转接样本。工具检查同一脚连续支撑时的真实世界顶点位置；即使代码错误地每帧重置锚点，也不能凭单帧锚点误差小而通过。它还独立检查连续两帧完整足底已在地面时的水平位移，不盲目信任 `planted` 标记。未观测到连续事件的指标输出 `null`，不输出虚假的“零滑移”。辅助网格也按共享的形态权重重建并检查最低高度。

## 3. 验证加速与制动

`groundingDynamics=` 日志逐 tick 输出轻量运动状态。存在多个猫实例时必须带稳定的 `engineID`，工具按实例独立验证；不能把不同实例交错的日志串成一条轨迹。单实例的本地时钟回退按新周期处理。分别以 60、30、15 Hz 的同一路径仿真验证，再对真实模拟器日志运行：

```sh
python3 scripts/cat_render/check_grounded_dynamics.py dynamics.log \
  --output /tmp/cat-grounding-dynamics.json
```

检查速度非负、加速度和 jerk 上限、位置位移与速度的一致性，以及越过目标平面的距离。默认上限为加速度 `0.42`、制动 `0.60`、jerk `1.8`；若产品参数改变，必须同时传入相应命令行参数或在日志记录中提供限制字段。路径应覆盖启动、较长直行、近距离落点、180°换向、边界受阻、主动停止，以及页面暂停后恢复。半秒一次的形态日志不能证明逐 tick 的 jerk 符合上限。

当前包含独立跑步的实现使用 `--acceleration-limit 2 --braking-limit 2.5 --jerk-limit 8`。额外覆盖腾空中改目标、腾空中取消、已有悬空脚时停车，以及相位推进加快后的足部修正释放和落地；这些条件比普通直行更容易暴露“支撑阶段正确，但切入触地时跳脚”的缺陷。

最终运行检查还追加 `--require-idle-rest`：必须观察到移动后恢复休息，且没有极小非零速度/加速度使状态机持续运行。收脚期间允许有限等待，不能靠展开面板暂停来掩盖没有进入休息的问题。

专用转身另用 `--require-disjoint-paw-footprints` 检查同时真实接地的足底凸包是否相交。该保守几何检查独立于单脚锁地，并保留最差脚对和帧；仍不代替完整腿部的形变与外观检查。

## 4. 验证转向连续性

在动力学命令追加 `--check-turns`，要求 `heading`、`yawVelocity`、`yawAcceleration`、`turnState`。`--require-turn-coverage` 还要求至少 20° 的原地转身与其后精确归零的休息状态。角度单位为弧度；默认上限为角速度 `0.85`、角加速度 `2.4`、角 jerk `12`，逐记录的 `angular*Limit` 字段优先。

脚本独立对真实 heading 差分，验证角速度和角加速度，并核对积分位移与记录的角状态，避免只验证自报数值。大幅转身的 `pivot` 阶段应已停止平移并回到非腾空、非过渡的步行姿态。普通小角度曲线跑步仍可调整方向，制动时残余角速度也应平滑释放，因此不会笼统禁止所有腾空帧或过渡帧的微小旋转。

专用 `turnEnter` / `turnStep` / `turnJunction` / `turnExit` 使用独立的角运动限制，并逐条写入日志。其五次曲线是解析求值，端点速度的梯形积分存在有界误差，检查使用 `J × dt³ / 12` 加 Float 舍入容差；不能仍假定每段都是旧的梯形数值积分，也不能任意放宽检查来隐藏转角跳变。

足底零漂移不能证明髋膝没有扭转，也不能证明换脚节奏自然。使用同一份 Dense 日志单独列出转身用时、脚掌落地次数、步频、最大足部修正及 yaw：

```sh
python3 scripts/cat_render/profile_grounded_turns.py runtime.log \
  --metadata /path/to/grounded_cat_motion.json \
  --mesh-report /tmp/cat-grounding-runtime.json \
  --output /tmp/cat-turn-profile.json
```

Debug 启动参数 `-CatGroundingAuditDense -CatAgileTurnScenario` 会通过普通 `setTarget` 接口运行有界的目标序列，覆盖静止大转向、长路径与连续改目标。结束后测试模式冻结引擎，必须重新无参数启动 App 才是正常交付状态。场景标签只表示测试意图；必须从实际角度、跑姿和腾空字段判断是否真的覆盖，不能因为事件名叫 `moving_reverse` 就宣称测到了跑中掉头。

响应报告以 `targetRevision` / `targetReceivedTime` 的控制器时钟配对，不使用场景计时器，也不冒充触屏端到端延迟。分别报告身体转出 1°、完整足掌离地、转至 90°/175°、进入目标 ±5° 并保持 0.2 秒、开始向目标移动以及落脚次数。提前换目标的事件按删失处理，未观察到的指标为 `null`。只有传入同一日志的 `--mesh-report` 才能给出实际脚掌离地时间；additive 头部先导层的响应不是包含新转身姿态在内的总头部转角。

离线镜像可传 `--poses /path/to/pose-samples.json`，输入文件使用对应的逐 tick dynamics JSON；它不能冒充真实 RealityKit 组件读回。

新增头颈先导键时，先用第 1 步的 `--baseline` 建立新缓存，再检查实际导出增量：

```sh
python3 scripts/cat_render/check_grounded_turn_shapes.py \
  --cache-dir /tmp/cat-grounding-audit \
  --metadata /path/to/grounded_cat_motion.json \
  --regions /path/to/turn-shapes.npz \
  --output /tmp/cat-turn-shapes.json
```

`--regions` 可省略；提供时仅使用其中的固定区顶点索引，不使用其形态增量作验证证据。检查旧键精确保留、全部足掌和辅助网格不受先导键影响、Z 方向不改变，以及步行/跑步/休息与三档幅度、倾身和头转极值的 4500 个组合。新增边长统计用于定位局部颈部变形，仍须看同机位前后图判断外观。

## 坐标与单位

- USDZ 计算数据：Z 向上，朝前为负 Y；转换为 RealityKit 的 `(x, z, -y)`。
- `sourceGround` 明确给出接触平面；不得用动画中某一帧包围盒最低点重新抬高模型。
- 源模型中的长度称为“源单位”，乘运行时 `scale` 后称为“场景单位”。这些值是 App 的场景标尺，不能未经校准直接宣称物理毫米。
- 资产误差阈值为 `1e-5` 源单位，运行足掌与地面误差阈值为 `1e-4` 场景单位。浮点舍入误差与可见滑步应分开判断。
