"""sailblack-genui: the agent half. Registers sb_board and a short prompt section."""

from . import board

NAME = "sailblack-genui"


def _prompt_section(session: dict) -> str:
    return board.PROMPT


def register(ctx):
    get_config = getattr(ctx, "get_config", None)
    if callable(get_config):
        board.set_config_reader(get_config)
    ctx.register_tool(name="sb_board", toolset="sailblack_genui", schema=board.SCHEMA, handler=board.sb_board)
    ctx.register_system_prompt_section(NAME, _prompt_section, max_chars=1000)
