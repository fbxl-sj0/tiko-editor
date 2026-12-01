"""Project: omaGUI tests; File: build_browser_clipboard.py.
Purpose: Build the browser clipboard fixture using the Windows FreeBASIC JS SDK.
Responsibilities: Configure the SDK environment and produce one bounded build.
This script does not build other consumers or deploy browser assets.
"""
import argparse
import os
from pathlib import Path
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sdk', type=Path, default=Path('C:/freebasic-js'))
    parser.add_argument('--output', type=Path, default=Path('build/browser-clipboard'))
    args = parser.parse_args()
    sdk = args.sdk.resolve(strict=True)
    toolkit = Path(__file__).resolve().parents[1]
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    environment = os.environ.copy()
    environment['PATH'] = os.pathsep.join(str(sdk / leaf) for leaf in (
        'toolchain/cmd-shims', 'toolchain/ucrt64/bin', 'toolchain/ucrt64/lib/emscripten'
    )) + os.pathsep + environment['PATH']
    environment['EMSDK_PYTHON'] = str(sdk / 'toolchain/ucrt64/bin/python.exe')
    for key, leaf in [('EMCC', 'emcc'), ('EMLD', 'emcc'), ('EMAS', 'emcc'), ('EMAR', 'emar')]:
        environment[key] = str(sdk / ('toolchain/cmd-shims/' + leaf + '.cmd'))
    environment['EM_CONFIG'] = str(sdk / 'toolchain/ucrt64/lib/emscripten/.emscripten')
    environment['BINARYEN_CORES'] = '1'
    environment['EMCC_BATCH_BUILD'] = '0'
    cache = Path(environment['LOCALAPPDATA']) / 'FreeBASIC/fbc-js'
    for key, leaf in [('EM_CACHE', 'em-cache'), ('EMCC_TEMP_DIR', 'emcc-temp')]:
        (cache / leaf).mkdir(parents=True, exist_ok=True)
        environment[key] = str(cache / leaf)
    subprocess.run([
        str(sdk / 'bin/fbc-js.exe'), str(toolkit / 'tests/browser_clipboard_smoke.bas'),
        '-i', str(toolkit), '-w', 'all', '-l', 'fbgfx',
        '-Wl', '-sALLOW_MEMORY_GROWTH=1', '-Wl', '-sSTACK_SIZE=4194304',
        '-Wl', '-sSTACK_OVERFLOW_CHECK=2', '-x', str(output / 'index.html')
    ], cwd=toolkit, env=environment, check=True, timeout=180)


if __name__ == '__main__':
    main()
# end of build_browser_clipboard.py
