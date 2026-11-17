"""Analytic C2 turns need a proven quadrature tolerance, not exact trapezoids."""
import argparse
import unittest

from check_grounded_dynamics import audit_turns


def curve_rows(jerk=400):
    duration, angle, dt = .52, .9, 1 / 60
    result = []
    for i in range(35):
        t = min(1., i * dt / duration)
        q = t ** 3 * (10 - 15 * t + 6 * t * t)
        velocity = angle * 30 * t * t * (1 - t) ** 2 / duration
        acceleration = angle * 60 * t * (1 - t) * (1 - 2 * t) / duration ** 2
        result.append({'time': i * dt, 'dt': dt, 'speed': 0., 'acceleration': 0.,
            'position': [0, 0, 0], 'heading': angle * q, 'yawVelocity': velocity,
            'yawAcceleration': acceleration, 'angularSpeedLimit': 3.7,
            'angularAccelerationLimit': 24., 'angularJerkLimit': jerk,
            'turnState': 'turnStep', 'runBlend': 0, 'gaitTransition': 0, 'expectedFlight': False})
    return result


class QuadratureTests(unittest.TestCase):
    def setUp(self):
        self.args = argparse.Namespace(angular_speed_limit=.85, angular_acceleration_limit=2.4,
            angular_jerk_limit=12., pivot_speed_tolerance=.025, require_turn_coverage=False)

    def test_analytic_curve_and_clipped_last_step_obey_jerk_bound(self):
        result = audit_turns(curve_rows(), self.args)
        self.assertGreater(result['maximumHeadingIntegrationError'], 1e-8)
        self.assertLessEqual(result['maximumHeadingIntegrationBudgetFraction'], 1.)
        self.assertTrue(result['passed'], result['violations'])

    def test_incorrectly_declared_low_jerk_is_rejected(self):
        result = audit_turns(curve_rows(jerk=12), self.args)
        self.assertFalse(result['passed'])
        self.assertTrue(any('angular jerk outside configured bound' in row['reasons'] for row in result['violations']))


if __name__ == '__main__':
    unittest.main()
