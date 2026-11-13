import Foundation
import CoreGraphics

// MARK: - 运动学引擎：步速同步防滑步 + 3D 程序化脊柱/尾巴参数（CatCompanion 模块）

struct CatLocomotionEngine {
    /// 一个完整步态循环的位移（单位坐标）。2D：10 帧画面走完这段距离，帧由位移驱动 → 任意移速都不滑步
    static let strideLength: CGFloat = 0.115

    /// 2D：由累计位移算帧号（防滑步核心）
    static func frameIndex(distance: CGFloat) -> Int {
        Int((distance / strideLength) * 10.0) % 10
    }

    // MARK: 3D 程序化参数（契约骨骼 Tail1-5 / Spine1-2 / Neck，模型到位后接 CatAvatar3DView）

    /// 尾巴惯性延迟摆动：每节相位滞后、振幅递增（真实猫尾巴从根部到尖端逐渐放大）
    static func tailSwing(phase: Double, segment: Int, speed: Double) -> Double {
        let lag = Double(segment) * 0.55
        let amp = 6.0 + Double(segment) * 2.5
        return sin(phase - lag) * amp * min(1.0, speed * 8 + 0.4)
    }

    /// 脊柱随步态的侧向弯曲（每节相位微差，形成波浪）
    static func spineBend(phase: Double, segment: Int) -> Double {
        sin(phase - Double(segment) * 0.35) * 2.2
    }

    /// 颈部水平稳定补偿（头保持水平，罗小黑式；与身体起伏反相）
    static func neckStabilize(phase: Double) -> Double {
        -sin(phase) * 1.6
    }

    /// 步频对齐：给定移速（单位/秒），返回动画应播放的速率倍率（walk_normal 用）
    static func playbackRate(speed: CGFloat, stride: CGFloat) -> Double {
        guard stride > 0 else { return 1 }
        return Double(speed / stride)
    }
}
