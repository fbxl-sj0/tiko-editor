"""
Project: Tiko Editor performance qualification
File: run_frame_performance.py
Purpose: Run one bounded benchmark with the existing packaged font assets.
Responsibilities: Compile into reused private paths and retain small reports.
This file does not clone sources, copy toolchains or change user settings.
"""
from pathlib import Path
import hashlib
import json
import os
import subprocess
import sys

repo = Path(__file__).resolve().parents[1]
work = repo / 'build/performance'
work.mkdir(parents=True, exist_ok=True)
platform, label = sys.argv[1:3]
if platform not in ('dos', 'win0', 'win2') or label not in ('before', 'after', 'profile'):
    raise SystemExit('Expected dos|win0|win2 before|after')
core = 'normal'
cycles = 'fixed 150000'
fixture_rows = 5000
word_compare = '--word-compare' in sys.argv[3:]
function_profile = '--function-profile' in sys.argv[3:]
source_root = repo
edit_location = 'end'
dos_backend = 'gas'
for option in sys.argv[3:]:
    if option.startswith('--dos-backend='):
        dos_backend = option.split('=', 1)[1]
        if platform != 'dos' or dos_backend not in ('gas', 'gcc'):
            raise SystemExit('Expected DOS --dos-backend=gas|gcc')
    elif option.startswith('--edit-location='):
        edit_location = option.split('=', 1)[1]
        if edit_location not in ('end', 'middle'):
            raise SystemExit('Expected --edit-location=end|middle')
    elif option.startswith('--source-root='):
        source_root = Path(option.split('=', 1)[1]).resolve()
        if not (source_root / 'tests/tiko_frame_performance.bas').is_file():
            raise SystemExit('Source root has no frame benchmark')
    elif option.startswith('--rows='):
        fixture_rows = int(option.split('=', 1)[1])
        if not 20 <= fixture_rows <= 5000:
            raise SystemExit('Expected --rows=20..5000')
    elif option.startswith('--core='):
        core = option.split('=', 1)[1]
    elif option.startswith('--cycles='):
        value = option.split('=', 1)[1]
        if value not in ('max', 'auto', '150000'):
            raise SystemExit('Expected --cycles=max|auto|150000')
        cycles = 'fixed 150000' if value == '150000' else value
if core not in ('normal', 'dynamic', 'auto'):
    raise SystemExit('Expected --core=normal|dynamic|auto')
report_platform = platform + ('-' + core if platform == 'dos' and core != 'normal' else '')
if platform == 'dos' and cycles != 'fixed 150000':
    report_platform += '-' + cycles
if platform == 'dos' and dos_backend != 'gas':
    report_platform += '-' + dos_backend
if fixture_rows != 5000:
    report_platform += '-rows' + str(fixture_rows)
if edit_location != 'end':
    report_platform += '-' + edit_location
if word_compare:
    if platform != 'dos':
        raise SystemExit('The private comparison object is compiled for DOS')
    report_platform += '-wordcmp'
if function_profile:
    if platform != 'dos' or dos_backend != 'gcc':
        raise SystemExit('Function instrumentation requires DOS GCC')
    report_platform += '-functions'
fbc_repo = Path('C:/Nextcloud/games/FreeBASIC_packages/fbc')
old_results = Path('C:/fb_corpus-dos-results/2026-10-04/tiko-fbvnc')
for asset in (repo / 'src/omaGUI-main/assets/fonts').glob('*.ogf'):
    installed = repo / 'bin/assets/fonts' / asset.name
    if not installed.is_file() or hashlib.sha256(asset.read_bytes()).digest() != hashlib.sha256(installed.read_bytes()).digest():
        raise SystemExit('Packaged font differs: ' + asset.name)
executable = repo / 'bin' / ('PERFDOS.EXE' if platform == 'dos' else 'frame-perf.exe')
command = ['C:/freebasic/' + ('fbc.exe' if platform == 'dos' else 'fbc64.exe'), '-O', '0' if platform == 'win0' else '2',
    '-w', 'all', '-i', str(source_root / 'src/omaGUI-main')]
env = dict(os.environ)
if platform != 'dos':
    command += ['-prefix', 'C:/FreeBASIC']
if platform == 'dos':
    cc = fbc_repo / 'build/research/dos-thread-libs/djgpp-cross/djgpp/bin/i586-pc-msdosdjgpp-gcc.exe'
    env['GCC'] = str(cc)
    for variable, tool in [('AS', 'as'), ('LD', 'ld'), ('AR', 'ar')]:
        env[variable] = str(cc.with_name(cc.name.replace('gcc', tool)))
    command += ['-target', 'dos', '-dos-threads', 'pdmlwp', '-arch', '586',
        '-fpu', 'x87', '-gen', dos_backend, '-prefix', str(old_results / 'prefix'),
        '-i', str(fbc_repo / 'inc'), '-l', 'watt', '-l', 'fbgfxmt', '-l', 'sfxmt']
if word_compare:
    comparison_object = work / 'str_comp.o'
    if not comparison_object.is_file():
        raise SystemExit('Build the private DOS comparison object first')
    command += ['-a', str(comparison_object)]
command += [str(source_root / 'tests/tiko_frame_performance.bas'), '-o', str(work / ('frame-' + platform + '.o')), '-x', str(executable)]
profile_object_hash = None
if function_profile:
    profile_object = work / 'dos_function_profile.o'
    profile_probe = json.loads((work / 'profile-probe.json').read_text())
    profile_object_hash = hashlib.sha256(profile_object.read_bytes()).hexdigest()
    if profile_object_hash != profile_probe['object_sha256'] or profile_probe['probe_calls'] < 2:
        raise SystemExit('Qualify the DOS instrumentation object first')
    command += ['-Wc', '-finstrument-functions', '-d', 'OMAGUI_PROFILE_FUNCTIONS', '-a', str(profile_object)]
compile_log = work / ('frame-' + platform + '-compile.log')
build_record = work / ('frame-' + platform + '-build.json')
object_hash = hashlib.sha256(comparison_object.read_bytes()).hexdigest() if word_compare else None
if '--run-only' in sys.argv[3:]:
    inputs = list((source_root / 'src').rglob('*.bas')) + list((source_root / 'src').rglob('*.bi'))
    inputs.append(source_root / 'tests/tiko_frame_performance.bas')
    if not executable.is_file() or any(p.stat().st_mtime_ns > executable.stat().st_mtime_ns for p in inputs):
        raise SystemExit('Existing benchmark is stale; compile it again')
    if not build_record.is_file():
        raise SystemExit('Existing benchmark has no build identity; compile it again')
    identity = json.loads(build_record.read_text())
    if identity.get('source_root', str(repo)) != str(source_root):
        raise SystemExit('Existing benchmark uses a different source root; compile it again')
    if platform == 'dos' and identity.get('dos_backend', 'gas') != dos_backend:
        raise SystemExit('Existing benchmark uses a different DOS backend; compile it again')
    if identity.get('runtime_object') != object_hash or identity.get('executable') != hashlib.sha256(executable.read_bytes()).hexdigest():
        raise SystemExit('Existing benchmark uses a different runtime object; compile it again')
    if identity.get('profile_object') != profile_object_hash:
        raise SystemExit('Existing benchmark uses different instrumentation; compile it again')
    print('REUSING_CURRENT_EXECUTABLE', flush=True)
else:
    with compile_log.open('w') as log:
        result = subprocess.run(command, env=env, stdout=log, stderr=subprocess.STDOUT)
    print('COMPILE_EXIT', result.returncode, flush=True)
    if result.returncode:
        print(compile_log.read_text(errors='replace')[-3500:])
        raise SystemExit(result.returncode)
    build_record.write_text(json.dumps({'runtime_object': object_hash, 'source_root': str(source_root), 'dos_backend': dos_backend,
        'profile_object': profile_object_hash,
        'executable': hashlib.sha256(executable.read_bytes()).hexdigest()}, indent=2) + '\n')
report = work / ('FRAME.TXT' if platform == 'dos' else 'FRAMEWIN.TXT')
if report.exists():
    report.unlink()
if function_profile:
    profile_path = work / 'FPROFILE.CSV'
    if profile_path.exists():
        if profile_path.is_symlink() or not profile_path.resolve().is_relative_to(work.resolve()):
            raise SystemExit('Unexpected function-profile output path')
        profile_path.unlink()
settings = work / 'settings'
settings.mkdir(exist_ok=True)
if platform == 'dos':
    compare_check = ('D:\\MEMCMP.EXE > D:\\MEMCMP.TXT\n'
        'D:\\BYTESPAN.EXE > D:\\BYTESPAN.TXT\n') if word_compare and not function_profile else ''
    # DOSBox-X otherwise raises itself above the runner's inherited priority.
    config = ('[sdl]\nfullscreen=false\noutput=surface\npriority=lower,lowest\n[dosbox]\nmemsize=128\nmachine=svga_s3\n'
        f'[cpu]\ncore={core}\ncputype=pentium\ncycles={cycles}\n[video]\nvmemsize=16\n'
        '[dos]\nlfn=true\n[midi]\nmididevice=none\n[autoexec]\n'
        f'mount c "{(repo / "bin").as_posix()}" -ro\nmount d "{work.as_posix()}"\nc:\n'
        'set LFN=y\nset TIKO_TEST_CONFIG=D:/settings\n'
        f'dir C:\\ > D:\\DIRECTORY.TXT\nD:\\CWSDPMI.EXE -p\n{compare_check}C:\\PERFDOS.EXE D:/FRAME.TXT {fixture_rows} {edit_location} > D:\\FRAMEOUT.TXT\nexit\n')
    config_path = work / ('frame-' + core + ('-' + cycles if cycles != 'fixed 150000' else '') + '.conf')
    config_path.write_text(config)
    run_command = ['C:/DOSBox-X/dosbox-x.exe', '-fastlaunch', '-conf', str(config_path)]
    env.update(SDL_VIDEODRIVER='dummy', SDL_AUDIODRIVER='dummy')
    print('DOSBOX_CORE', core, 'DOSBOX_CYCLES', cycles, flush=True)
else:
    env['TIKO_TEST_CONFIG'] = str(settings)
    run_command = [str(executable), str(report), str(fixture_rows), edit_location]
with (work / ('frame-' + report_platform + '-run.log')).open('wb') as log:
    process = subprocess.Popen(run_command, cwd=work, env=env, stdout=log, stderr=subprocess.STDOUT)
    print('RUN_PID', process.pid, flush=True)
    try:
        status = process.wait(timeout=300)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait()
        status = -1
report_text = report.read_text(errors='replace') if report.exists() else ''
expected_navigation = ('caret navigation inside viewport;' if edit_location == 'middle'
    else 'caret navigation near document end;')
if expected_navigation not in report_text:
    raise SystemExit('Benchmark did not execute the requested editing location')
(work / ('frame-' + report_platform + '-' + label + '.txt')).write_text(report_text)
print(report_text, flush=True)
print('RUN_EXIT', status, flush=True)
if word_compare and not function_profile:
    comparison_text = (work / 'MEMCMP.TXT').read_text(errors='replace')
    print(comparison_text, flush=True)
    if 'comparisons, 0 failures' not in comparison_text:
        raise SystemExit('DOS runtime comparison checks failed')
    span_text = (work / 'BYTESPAN.TXT').read_text(errors='replace')
    print(span_text, flush=True)
    if 'comparisons,  0 failures' not in span_text:
        raise SystemExit('DOS GUI byte span checks failed')
if function_profile:
    profile_path = work / 'FPROFILE.CSV'
    if not profile_path.is_file() or profile_path.read_text().splitlines()[0] != 'error,0':
        raise SystemExit('DOS function instrumentation failed')
    print('FUNCTION_PROFILE_PASS', profile_path.stat().st_size, flush=True)
raise SystemExit(0 if status == 0 and 'FRAME_PERFORMANCE_PASS' in report_text else 1)
# end of run_frame_performance.py
