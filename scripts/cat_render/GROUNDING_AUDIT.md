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
- 呼吸与加减速倾身形态键对所有足掌顶点的位移为零。
- 导出实际形态键、网格边和来源哈希，供运行日志独立重建。缓存哈希不匹配会拒绝继续，不能拿旧资产缓存证明新资产通过。

## 2. 验证 RealityKit 实际权重

以 Debug 参数 `-CatGroundingAudit` 启动 App，保存包含 `groundingAudit=` 的日志。审计代码在写入组件后读回 body 的形态权重；`bodyKeyCount` 应与资产缓存自动计算的数量一致，`maxAssignedWeightError` 应为零。

```sh
python3 scripts/cat_render/check_grounded_runtime.py runtime.log \
  --cache-dir /tmp/cat-grounding-audit \
  --output /tmp/cat-grounding-runtime.json
```

工具从真实 USDZ 的每个形态增量重建整个身体，变换到运行时世界坐标。支撑足逐顶点与记录的世界锚点和落脚朝向比较，不依赖两个日志样本之间是否发生过抬脚。报告同时提供全身最低高度、形态键写入误差，以及相对于修正前形态和原始 Sneak 的网格边长变化。

通过条件是接地、完整足掌与权重完整性；边长统计用于评估变形，不能单凭一个短边的高比率判断撕裂。报告同时列出长度超过 `0.008` 源单位的边、绝对伸长量，以及既超过两倍又伸长超过 `0.02` 场景单位的边数。自然程度仍需观看实际启动、转向、停步。

## 3. 验证加速与制动

`groundingDynamics=` 日志逐 tick 输出轻量运动状态。存在多个猫实例时必须带稳定的 `engineID`，工具按实例独立验证；不能把不同实例交错的日志串成一条轨迹。单实例的本地时钟回退按新周期处理。分别以 60、30、15 Hz 的同一路径仿真验证，再对真实模拟器日志运行：

```sh
python3 scripts/cat_render/check_grounded_dynamics.py dynamics.log \
  --output /tmp/cat-grounding-dynamics.json
```

检查速度非负、加速度和 jerk 上限、位置位移与速度的一致性，以及越过目标平面的距离。默认上限为加速度 `0.42`、制动 `0.60`、jerk `1.8`；若产品参数改变，必须同时传入相应命令行参数或在日志记录中提供限制字段。路径应覆盖启动、较长直行、近距离落点、180°换向、边界受阻、主动停止，以及页面暂停后恢复。半秒一次的形态日志不能证明逐 tick 的 jerk 符合上限。

## 坐标与单位

- USDZ 计算数据：Z 向上，朝前为负 Y；转换为 RealityKit 的 `(x, z, -y)`。
- `sourceGround` 明确给出接触平面；不得用动画中某一帧包围盒最低点重新抬高模型。
- 源模型中的长度称为“源单位”，乘运行时 `scale` 后称为“场景单位”。这些值是 App 的场景标尺，不能未经校准直接宣称物理毫米。
- 资产误差阈值为 `1e-5` 源单位，运行足掌与地面误差阈值为 `1e-4` 场景单位。浮点舍入误差与可见滑步应分开判断。
