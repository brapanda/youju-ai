"""Read-only check of the PropTx sync gate. Prints no credentials/token."""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from app.core.config import get_settings  # noqa: E402
from app.core.db import SessionLocal  # noqa: E402
from app.models.domain import ModuleConfig, ProviderAllowlist  # noqa: E402
from app.repositories.proptx_repository import provider_allowed, source_active  # noqa: E402

SOURCE_CODE = "proptx-on"
CONFIG_KEY = f"proptx.source_active.{SOURCE_CODE}"


def main() -> int:
    settings = get_settings()
    with SessionLocal() as session:
        allow = session.get(ProviderAllowlist, "proptx")
        config = session.get(ModuleConfig, CONFIG_KEY)

        print(f"configured_base_url={settings.proptx_base_url}")
        print(f"allowlist_exists={allow is not None}")
        print(f"allowlist_active={allow.active if allow else None}")
        print(f"allowlist_base_url={allow.base_url if allow else None}")
        print(f"module_config_exists={config is not None}")
        print(f"module_config_enabled={config.enabled if config else None}")
        print(f"module_config_value={config.config.get('value') if config else None}")
        print(f"provider_allowed={provider_allowed(session, 'proptx', settings.proptx_base_url)}")
        print(f"source_active={source_active(session, CONFIG_KEY, False)}")
        print(
            "sync_enabled="
            + str(
                provider_allowed(session, "proptx", settings.proptx_base_url)
                and source_active(session, CONFIG_KEY, False)
            ).lower()
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
