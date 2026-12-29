#!/usr/bin/env python3
"""Merge Bash and PowerShell results into junit.xml and coverage.xml for genbadge."""
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

results = Path(sys.argv[1])

suites = ET.Element("testsuites")
for name in ("bash-junit.xml", "powershell-junit.xml"):
    suites.extend(ET.parse(results / name).getroot().iter("testsuite"))
ET.ElementTree(suites).write(results / "junit.xml")

bash = ET.parse(results / "bash-coverage.xml").getroot()
covered = int(bash.get("lines-covered"))
valid = int(bash.get("lines-valid"))

powershell = {}
for row in (results / "powershell-coverage.txt").read_text(encoding="utf-8-sig").split("\n"):
    if row.strip():
        line, hit = map(int, row.split())
        powershell[line] = powershell.get(line, 0) | hit
covered += sum(powershell.values())
valid += len(powershell)

rate = str(covered / valid)
ET.ElementTree(ET.Element("coverage", {
    "line-rate": rate, "lines-covered": str(covered), "lines-valid": str(valid),
    "branch-rate": "0", "branches-covered": "0", "branches-valid": "0",
    "complexity": "0", "version": "1", "timestamp": "0",
})).write(results / "coverage.xml")
print(f"Line coverage: {covered}/{valid}")
