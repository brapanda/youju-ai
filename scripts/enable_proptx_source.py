"""Explicitly enable or disable the controlled PropTx sync configuration.

This does not read or write the provider token. It only writes the local
allowlist/ModuleConfig rows that gate the adapter. Run through
deploy/run_python.sh so the root-owned env file is not required by this script.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from app.core.config import get_settings  # noqa: E402
from app.core.db import SessionLocal  # noqa: E402
from app.models.domain import ModuleConfig, ProviderAllowlist  # noqa: E402

SOURCE_CODE = "proptx-on"


def main() -> int:
    parser = argparse.ArgumentParser()
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--enable", action="store_true")
    group.add_argument("--disable", action="store_true")
    args = parser.parse_args()

    settings = get_settings()
    active = args.enable

    with SessionLocal() as session:
        allow = session.get(ProviderAllowlist, "proptx")
        if allow is None:
            allow = ProviderAllowlist(
                provider_code="proptx",
                base_url=settings.proptx_base_url,
                capabilities={"sync": True, "resources": "normalised"},
                auth_config_ref="PROPTX_API_KEY",
                active=active,
            )
            session.add(allow)
        else:
            allow.base_url = settings.proptx_base_url
            allow.auth_config_ref = "PROPTX_API_KEY"
            allow.active = active

        key = f"proptx.source_active.{SOURCE_CODE}"
        config = session.get(ModuleConfig, key)
        if config is None:
            config = ModuleConfig(key=key, config={"value": active}, enabled=True)
            session.add(config)
        else:
            config.config = {"value": active}
            config.enabled = True
        session.commit()

    print(f"proptx_provider_allowlist={'enabled' if active else 'disabled'}")
    print(f"proptx_source_config={'enabled' if active else 'disabled'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
