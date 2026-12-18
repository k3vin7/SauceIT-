"""Run with Blender 5.2 --background --factory-startup --python."""
from pathlib import Path
import runpy

path = Path(__file__)
common = path.parent.parent / "Stage3_SauceRack" / "Stage3_SauceRack_build.py"
runpy.run_path(str(common))["build"](path, pump=True)
