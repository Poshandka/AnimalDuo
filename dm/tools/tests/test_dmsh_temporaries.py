"""Exercise the offline translator's temporary handling without game assets."""
import ast
import collections
import os
from pathlib import Path
import re
import subprocess
from typing import Any
import unittest
from unittest.mock import Mock


def translator():
    # Loading the whole command-line driver would launch a translation job.
    path = Path(__file__).resolve().parents[2] / 'gfx/tools/dmsh_build.py'
    tree = ast.parse(path.read_text())
    tree.body = [n for n in tree.body if isinstance(n, ast.FunctionDef)
                 and n.name in ('finish', 'vs_live_predicates')]
    ns: dict[str, Any] = dict(os=os, re=re, collections=collections, loc={'test': ('fixture', 0)},
              out='lib', XC=['--msl'], dmsh_atomic=Mock(), subprocess=Mock(), spv_single_lane=Mock())
    ns['dmsh_atomic'].cross_args.side_effect = lambda args, path: args
    ns['subprocess'].run.return_value = subprocess.CompletedProcess([], 1, stderr='stop at emission')
    exec(compile(tree, str(path), 'exec'), ns)
    return ns


class Temporaries(unittest.TestCase):
    def test_fragment_initialization_is_stage_local(self):
        tools = translator()
        for stage in ('ps', 'vs', 'cs', 'ps'):
            tools['finish']('test', 'tmp', {'stage': stage}, None)
            command = tools['subprocess'].run.call_args.args[0]
            self.assertEqual(command.count('--force-zero-initialized-variables'), int(stage == 'ps'))
            self.assertIn('--msl', command)
        self.assertEqual(tools['XC'], ['--msl'])

    def test_dead_predicate_chain_and_shared_reference(self):
        sweep = translator()['vs_live_predicates']
        live = '    bool _10 = _2 > 0.0;\n'
        dead = ('    bool _11 = !_10;\n'
                '    bool _12 = _10 || _11;\n'
                '    bool _13 = (_12 ? (-1) : 0) != 0;\n')
        self.assertEqual(sweep(live + dead), '')
        read = '    if (_10) { out.x = 1; }\n'
        self.assertEqual(sweep(live + dead + read), live + read)
        read = '    out.x = _13;\n'
        self.assertEqual(sweep(live + dead + read), live + dead + read)

    def test_unknown_loads_calls_and_live_values_survive(self):
        src = ('    int _1 = atomic_fetch_add_explicit(ptr, 1, memory_order_relaxed);\n'
               '    bool _2 = _1 > 0.0;\n'
               '    bool _20 = !_2;\n'
               '    int _3 = *ptr;\n'
               '    bool _4 = named_function(_20);\n'
               '    bool _5 = (*spvDescriptorSet0.vp_c4)._m0[index].x;\n')
        dead = '    bool _6 = (_4 ? (-1) : 0) != 0;\n'
        self.assertEqual(translator()['vs_live_predicates'](src + dead), src)
