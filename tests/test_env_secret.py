from __future__ import annotations

import os
import stat

from scripts.set_env_secret import update_env_file


def test_update_env_file_replaces_existing_key_without_echo(tmp_path) -> None:
    env_file = tmp_path / "youju.env"
    env_file.write_text(
        "DATABASE_URL=postgres://example\nPROPTX_API_KEY=old\nSYNC_INTERVAL_MINUTES=15\n",
        encoding="utf-8",
    )

    update_env_file(env_file, "PROPTX_API_KEY", "new-secret")

    content = env_file.read_text(encoding="utf-8")
    assert "PROPTX_API_KEY=new-secret" in content
    assert "PROPTX_API_KEY=old" not in content
    assert "DATABASE_URL=postgres://example" in content
    assert stat.S_IMODE(os.stat(env_file).st_mode) == 0o600
    assert list(tmp_path.glob(".*.tmp")) == []


def test_update_env_file_adds_missing_key(tmp_path) -> None:
    env_file = tmp_path / "youju.env"
    env_file.write_text("A=1\n", encoding="utf-8")

    update_env_file(env_file, "PROPTX_API_KEY", "secret")

    assert env_file.read_text(encoding="utf-8").splitlines() == [
        "A=1",
        "PROPTX_API_KEY=secret",
    ]
