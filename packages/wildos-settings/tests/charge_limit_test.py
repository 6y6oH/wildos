#!/usr/bin/env python3
"""data/settings-charge-limit against a made-up /sys/class/power_supply: the
limit is set on every battery that takes one, remembered, put back later, and
a value the laptop refuses leaves everything as it was.

Run it with python3, not as root."""
import os
import subprocess
import tempfile
import unittest

SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'data', 'settings-charge-limit')


class ChargeLimit(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.dir = folder.name
        os.mkdir(self.dir + '/supply')
        self.file('AC/type', 'Mains')
        # A mouse's battery has no limit to set.
        self.file('hid-mouse/type', 'Battery')
        with open(SCRIPT, encoding='utf-8') as f:
            text = f.read()
        for old, new in (('/sys/class/power_supply', self.dir + '/supply'), ('/var/lib/wildos', self.dir + '/state'), ('sleep 2', 'sleep 0')):
            self.assertIn(old, text)
            text = text.replace(old, new)
        self.script = self.dir + '/script'
        with open(self.script, 'w', encoding='utf-8') as f:
            f.write(text)

    def path(self, name):
        return f'{self.dir}/supply/{name}'

    def file(self, name, value):
        os.makedirs(os.path.dirname(self.path(name)), exist_ok=True)
        with open(self.path(name), 'w', encoding='utf-8') as f:
            f.write(value + '\n')

    def battery(self, name, end='100', start=None, types=None):
        self.file(name + '/type', 'Battery')
        self.file(name + '/charge_control_end_threshold', end)
        if start is not None:
            self.file(name + '/charge_control_start_threshold', start)
        if types:
            self.file(name + '/charge_types', types)

    def read(self, name):
        with open(self.path(name), encoding='utf-8') as f:
            return f.read().strip()

    def state(self, name='charge-limit'):
        try:
            with open(f'{self.dir}/state/{name}', encoding='utf-8') as f:
                return f.read().split()
        except FileNotFoundError:
            return None

    def run_script(self, *args):
        done = subprocess.run(['sh', self.script, *args], capture_output=True, text=True, check=False)
        self.assertEqual(done.stderr, '')
        return done.returncode

    def test_set_and_off(self):
        self.battery('BAT0', start='0')
        self.battery('BAT1')
        self.assertEqual(self.run_script('80'), 0)
        self.assertEqual(self.read('BAT0/charge_control_end_threshold'), '80')
        self.assertEqual(self.read('BAT0/charge_control_start_threshold'), '75')
        self.assertEqual(self.read('BAT1/charge_control_end_threshold'), '80')
        self.assertEqual(self.state(), ['80'])
        self.assertEqual(self.run_script('60'), 0)
        self.assertEqual(self.read('BAT0/charge_control_start_threshold'), '55')
        self.assertEqual(self.run_script('off'), 0)
        self.assertEqual(self.read('BAT0/charge_control_end_threshold'), '100')
        self.assertEqual(self.read('BAT0/charge_control_start_threshold'), '0')
        self.assertIsNone(self.state())

    def test_dell_way_of_charging(self):
        self.battery('BAT0', start='50', types='Fast [Standard] Custom')
        self.assertEqual(self.run_script('70'), 0)
        self.assertEqual(self.read('BAT0/charge_types'), 'Custom')

    def test_put_back_after_a_restart(self):
        self.battery('BAT0', start='0')
        self.run_script('80')
        self.battery('BAT0', start='0')
        self.assertEqual(self.run_script('restore'), 0)
        self.assertEqual(self.read('BAT0/charge_control_end_threshold'), '80')
        self.assertEqual(self.read('BAT0/charge_control_start_threshold'), '75')

    def test_nothing_remembered(self):
        self.battery('BAT0')
        self.assertEqual(self.run_script('restore'), 0)
        self.assertEqual(self.read('BAT0/charge_control_end_threshold'), '100')

    def test_refused(self):
        self.battery('BAT0', end='80', start='75')
        self.battery('BAT1', end='100')
        os.chmod(self.path('BAT1/charge_control_end_threshold'), 0o444)
        self.assertEqual(self.run_script('60'), 4)
        self.assertEqual(self.read('BAT0/charge_control_end_threshold'), '80')
        self.assertEqual(self.read('BAT0/charge_control_start_threshold'), '75')
        self.assertIsNone(self.state())
        self.assertEqual(self.state('charge-limit-refused'), ['60'])

    def test_no_support_and_bad_requests(self):
        self.assertEqual(self.run_script('80'), 3)
        for bad in ((), ('75',), ('80; id',)):
            self.assertEqual(subprocess.run(['sh', self.script, *bad], capture_output=True, check=False).returncode, 2)


if __name__ == '__main__':
    unittest.main()
