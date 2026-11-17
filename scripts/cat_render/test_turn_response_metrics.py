"""Regression cases for censoring, wrapped headings and physical-foot evidence."""
import math
import unittest

from turn_response_metrics import attach_scenario_labels, response_events, stop_responses, summarize_responses


META = {'turnLeftKey': 'left', 'turnRightKey': 'right', 'turnLeadAngleDegrees': 8}


def sample(time, heading=0, target=None, revision=0, engine='one', planted=True, head=0):
    row = {'time': time, 'dt': .1, 'heading': math.radians(heading), 'position': [0, 0, 0],
           'speed': 0, 'acceleration': 0, 'yawVelocity': 0, 'yawAcceleration': 0,
           'target': target, 'targetRevision': revision,
           'targetReceivedTime': .1 if revision else 0, 'engineID': engine}
    pose = {'time': time, 'engineID': engine, 'rest': 1, 'weights': {'left': head},
            'anchors': {'LF': {'planted': planted}}, 'runBlend': 0}
    return row, pose


def bearing(degrees):
    value = math.radians(degrees)
    return [math.sin(value), 0, math.cos(value)]


class ResponseTests(unittest.TestCase):
    def test_replaced_target_is_censored_and_identical_command_is_an_event(self):
        pairs = [sample(0), sample(.1, target=bearing(180), revision=1),
                 sample(.2, target=bearing(180), revision=2)]
        pairs[-1][0]['targetReceivedTime'] = .2
        events = response_events(*zip(*pairs), META)
        self.assertEqual(len(events), 2)
        self.assertEqual(events[0]['endReason'], 'targetReplaced')
        self.assertIsNone(events[0]['bodyResponseSeconds'])
        self.assertTrue(events[0]['rightCensoredBeforeAlignment'])
        self.assertEqual(summarize_responses(events)['stationaryNear180']['bodyResponseSeconds']['observations'], 0)

    def test_crossing_pi_is_a_small_continuous_rotation(self):
        pairs = [sample(0, 170)] + [sample(t, h, bearing(-90), 1)
                    for t, h in [(.1, 179), (.2, -179), (.3, -160), (.4, -100), (.5, -90), (.6, -90), (.7, -90), (.8, -90)]]
        event = response_events(*zip(*pairs), META)[0]
        self.assertAlmostEqual(event['initialRequestedDegrees'], 100)
        self.assertAlmostEqual(event['turn90Seconds'], .3)
        self.assertEqual(event['maximumWrongWayAngleDegrees'], 0)
        self.assertTrue(event['alignmentObserved'])

    def test_logical_lift_is_not_physical_clearance(self):
        pairs = [sample(0)] + [sample(t, target=bearing(90), revision=1, planted=False) for t in [.1, .2, .3]]
        geometry = [{'time': t, 'feet': {'LF': {'minimumAboveGround': z}}}
                    for t, z in [(0, 0), (.1, 0), (.2, .0001), (.3, .003)]]
        event = response_events(*zip(*pairs), META, geometry)[0]
        self.assertEqual(event['logicalLiftoffSeconds'], 0)
        self.assertAlmostEqual(event['physicalLiftoffSeconds'], .2)
        self.assertIsNone(response_events(*zip(*pairs), META)[0]['physicalLiftoffSeconds'])

    def test_interleaved_engines_do_not_share_baselines(self):
        pairs = [sample(0, engine='one'), sample(0, engine='two'),
                 sample(.1, target=bearing(90), revision=1, engine='one'),
                 sample(.1, target=bearing(-90), revision=1, engine='two')]
        events = response_events(*zip(*pairs), META)
        self.assertEqual({event['engineID']: round(event['initialRequestedDegrees']) for event in events}, {'one': 90, 'two': -90})
        self.assertTrue(all(not event['leftCensored'] for event in events))

    def test_controller_clock_is_not_scenario_clock(self):
        pairs = [sample(0), sample(.1, target=bearing(90), revision=1),
                 sample(.2, heading=2, target=bearing(90), revision=1)]
        for row, _ in pairs[1:]:
            row['targetReceivedTime'] = .05
        events = response_events(*zip(*pairs), META)
        attach_scenario_labels(events, [{'event': 'standing_left_90', 'step': 1, 'time': 100., 'target': bearing(90)}])
        self.assertEqual(events[0]['scenarioClockTime'], 100.)
        self.assertAlmostEqual(events[0]['bodyResponseSeconds'], .15)

    def test_capture_begins_mid_target_without_known_initial_pose(self):
        pairs = [sample(2., heading=40, target=bearing(90), revision=1),
                 sample(2.1, heading=50, target=bearing(90), revision=1)]
        events = response_events(*zip(*pairs), META)
        self.assertTrue(events[0]['leftCensored'])
        self.assertEqual(summarize_responses(events)['stationaryLarge']['events'], 0)

    def test_idle_cancel_is_not_moving_cancel_coverage(self):
        pairs = [sample(0), sample(.1, revision=1)]
        event = stop_responses(*zip(*pairs))[0]
        self.assertTrue(event['explicitStopRevision'])
        self.assertTrue(event['alreadyStoppedAtRequest'])
        self.assertIsNone(event['allFeetAtGroundSeconds'])

    def test_arrival_and_external_cancel_are_separate(self):
        pairs = [sample(0, target=bearing(90), revision=1), sample(.1, revision=1)]
        event = stop_responses(*zip(*pairs))[0]
        self.assertFalse(event['explicitStopRevision'])
        self.assertEqual(event['time'], .1)


if __name__ == '__main__':
    unittest.main()
