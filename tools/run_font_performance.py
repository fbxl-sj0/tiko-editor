"""Tiko font performance runner.

Compile the same font probe for Windows and DOS, reuse one output directory,
and record phase times from a bounded DOSBox-X process. Never copies sources,
fonts or complete toolchains. Does not replace installed compiler packages.
"""
from pathlib import Path
import os
import shutil
import subprocess
import sys

repo = Path(__file__).resolve().parents[1]
work = repo / 'build/performance'
work.mkdir(parents=True, exist_ok=True)
platform = sys.argv[1]
label = sys.argv[2]
fbc = Path('C:/freebasic/fbc.exe')
fbc_repo = Path('C:/Nextcloud/games/FreeBASIC_packages/fbc')
old_results = Path('C:/fb_corpus-dos-results/2026-10-04/tiko-fbvnc')
source = repo / 'tests/tiko_font_performance.bas'
font_root = repo / 'src/omaGUI-main/assets/fonts'
executable = work / ('FONTDOS.EXE' if platform == 'dos' else 'font-win.exe')
command = [str(fbc), '-O', '2', '-w', 'all', '-i', str(repo / 'src/omaGUI-main')]
env = dict(os.environ)
if platform == 'dos':
    cc = fbc_repo / 'build/research/dos-thread-libs/djgpp-cross/djgpp/bin/i586-pc-msdosdjgpp-gcc.exe'
    env['GCC'] = str(cc)
    for variable, tool in [('AS', 'as'), ('LD', 'ld'), ('AR', 'ar')]:
        env[variable] = str(cc.with_name(cc.name.replace('gcc', tool)))
    command += ['-target', 'dos', '-dos-threads', 'pdmlwp', '-arch', '586',
        '-fpu', 'x87', '-gen', 'gas', '-prefix', str(old_results / 'prefix'),
        '-i', str(fbc_repo / 'inc'), '-l', 'watt', '-l', 'fbgfxmt', '-l', 'sfxmt']
command += [str(source), '-x', str(executable)]
with (work / ('font-' + platform + '-compile.log')).open('w') as log:
    result = subprocess.run(command, env=env, stdout=log, stderr=subprocess.STDOUT)
print('COMPILE_EXIT', result.returncode, flush=True)
if result.returncode:
    print((work / ('font-' + platform + '-compile.log')).read_text(errors='replace')[-3000:])
    raise SystemExit(result.returncode)
report = work / 'FONT.TXT'
if report.exists():
    report.unlink()
if platform == 'dos':
    cws = work / 'CWSDPMI.EXE'
    if not cws.exists():
        shutil.copy2(old_results / 'packages/tiko-msdos/CWSDPMI.EXE', cws)
    config = ('[sdl]\nfullscreen=false\noutput=surface\n[dosbox]\nmemsize=128\nmachine=svga_s3\n'
        '[cpu]\ncore=normal\ncputype=pentium\ncycles=fixed 150000\n[video]\nvmemsize=16\n'
        '[dos]\nlfn=true\n[midi]\nmididevice=none\n[autoexec]\n'
        f'mount c "{work.as_posix()}"\nmount d "{font_root.as_posix()}" -ro\nc:\n'
        'set LFN=y\nFONTDOS.EXE D:/ > CONSOLE.TXT\nexit\n')
    (work / 'font.conf').write_text(config)
    run_command = ['C:/DOSBox-X/dosbox-x.exe', '-fastlaunch', '-conf', str(work / 'font.conf')]
    env.update(SDL_VIDEODRIVER='dummy', SDL_AUDIODRIVER='dummy')
else:
    run_command = [str(executable), str(font_root)]
with (work / ('font-' + platform + '-run.log')).open('wb') as log:
    process = subprocess.Popen(run_command, cwd=work, env=env, stdout=log, stderr=subprocess.STDOUT)
    print('RUN_PID', process.pid, flush=True)
    try:
        status = process.wait(timeout=300)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait()
        status = -1
if report.exists():
    text = report.read_text(errors='replace')
    (work / ('font-' + platform + '-' + label + '.txt')).write_text(text)
    print(text, flush=True)
else:
    text = ''
print('RUN_EXIT', status, flush=True)
raise SystemExit(0 if status == 0 and 'FONT_PERFORMANCE_PASS' in text else 1)
# end of run_font_performance.py
