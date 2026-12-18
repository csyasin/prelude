#!/usr/bin/env python3
"""One-time migration; Python 3.11+. Does not execute scripts or overwrite input."""
import sys, tomllib, shlex
from pathlib import Path

def convert(text):
    document = tomllib.loads(text)
    leader = document.get('leader', {'key':'space', 'modifiers':['control']})
    lines = ['# Prelude', '']
    if leader != {'key':'space', 'modifiers':['control']}:
        print('请在 Prelude 偏好设置中单独设置激活快捷键。', file=sys.stderr)
    def visit(nodes, depth):
        for node in nodes:
            key, name = node['key'], node['name']
            if key == ' ':
                key = '<space>'
            if key in ('#', '\t', '<tab>') or any(c in name for c in '\r\n:') or name.startswith('- '):
                raise ValueError('Reserved key or name delimiter; migrate manually: ' + name)
            declaration = '    ' * depth + f'{key} {name}'
            if 'action' in node:
                script = node['action']
                if script == 'open -t "$HOME/.config/prelude/config.toml"':
                    script = 'open -t "$HOME/.config/prelude/preluderc"'
                if '\n' in script or '\r' in script:
                    # Encode newlines with zsh ANSI-C quoting, keeping the DSL single-line.
                    escaped = script.replace('\\', '\\\\').replace("'", "\\'").replace('\n', '\\n').replace('\r', '\\r')
                    script = "/bin/zsh -f -c $'" + escaped + "'"
                lines.append(f'{declaration} : {script}')
            else:
                lines.append(declaration)
                visit(node['children'], depth + 1)
    visit(document['keys'], 0)
    return '\n'.join(lines) + '\n'

if __name__ == '__main__':
    source, destination = map(Path, sys.argv[1:])
    result = convert(source.read_text())
    with destination.open('x') as output: output.write(result)
