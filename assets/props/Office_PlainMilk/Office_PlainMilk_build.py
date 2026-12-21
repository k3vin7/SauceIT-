"""Rebuild just this product with the same profile as its vending sample."""
from pathlib import Path
from runpy import run_path

root = Path(__file__).resolve().parent
run_path(str(root.parent / "Office_Vending" / "Office_Vending_build.py"))["build"](root.name)
