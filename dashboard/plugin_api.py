"""Backend for the desktop half: GET /api/plugins/sailblack-genui/boards/<id> and /style."""

import importlib.util
from pathlib import Path

from fastapi import APIRouter
from fastapi.responses import JSONResponse

ROOT = Path(__file__).resolve().parent.parent
_spec = importlib.util.spec_from_file_location("sailblack_genui_board", ROOT / "board.py")
board = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(board)

router = APIRouter()


@router.get("/boards/{board_id}")
async def get_board(board_id: str):
    data = board.load(board_id)
    if data is None:
        return JSONResponse({"error": "not found"}, status_code=404)
    return data


@router.get("/style")
async def get_style():
    return {"css": (ROOT / "desktop" / "board.css").read_text(encoding="utf-8")}
