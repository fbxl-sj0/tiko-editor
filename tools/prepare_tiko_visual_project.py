#!/usr/bin/env python3
"""
Project: Tiko Editor Visual Checks
File: prepare_tiko_visual_project.py
Purpose: Make an isolated source project for the saved main-editor references.
Responsibilities: Copy actual legacy sources and write compatible project metadata.
This file intentionally does not change the original project or run the editor.
"""

import argparse
import shutil
from pathlib import Path


# Retain the actual source text and the file grouping shown in both references.
HEADER_FILES = (
    "clsApp", "clsConfig", "clsDB2", "clsDocument", "clsTopTabCtl",
    "frmAbout", "frmBookmarks", "frmBuildConfig", "frmCommandLine",
    "frmEditorHScroll", "frmEditorVScroll", "frmExplorer", "frmFindInFiles",
    "frmFindReplace", "frmFunctions", "frmGoto", "frmKeyboard", "frmListView",
    "frmMain", "frmMainOnCommand", "frmMainOnNotify", "frmOptions",
    "frmOptionsColors", "frmOptionsCompiler", "frmOptionsEditor",
    "frmOptionsEditor2", "frmOptionsGeneral", "frmOptionsKeywords", "frmOptionsLocal",
)


def main():
    repository = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, help="Private generated-fixture directory")
    arguments = parser.parse_args()
    fixture = arguments.directory.resolve()
    if fixture == repository or fixture == repository / "src":
        parser.error("the fixture must have its own directory")
    sources = fixture / "src"
    sources.mkdir(parents=True, exist_ok=True)

    entries = [("tiko.bas", "tiko_windows_legacy.bas", 1, -1)]
    entries.append(("tiko.rc", "tiko.rc", 4, 0))
    entries.extend((name + ".bi", name + ".bi", 5, 0) for name in HEADER_FILES)
    entries.extend((name + ".inc", name + ".inc", 3, -1) for name in ("frmMain", "frmMainOnNotify"))
    for filename, original, _, _ in entries:
        shutil.copyfile(repository / "src" / original, sources / filename)

    metadata = [
        "' PROJECT FILE", "ProjectBuild=native-gui-release",
        "ProjectOther32=", "ProjectOther64=", "ActiveTab=0",
    ]
    for filename, _, file_type, tab_index in entries:
        metadata.extend((
            "File=./src/" + filename, f"FileType={file_type}",
            f"TabIndex={tab_index}", "FirstLine=0", "Position=0", "FileEnd=[-]",
        ))
    project_path = fixture / "tiko.tiko"
    project_path.write_text("\r\n".join(metadata) + "\r\n", encoding="utf-16", newline="")
    print(f"Prepared {len(entries)} actual sources in {project_path}")


if __name__ == "__main__":
    main()

# end of prepare_tiko_visual_project.py
