"""Validate and compile the single species declaration, using local native records only."""
from pathlib import Path
import subprocess, sys
root=Path(__file__).resolve().parents[1]
for name in ("build_ecology_species_registry.py","prepare_ecology_catalog.py"):
    subprocess.run([sys.executable,str(root/"tools"/name)],cwd=root,check=True)
