# Source snapshot provenance

This branch is an independent root snapshot of the authorized backend source
directory `/home/dell/youju-ai-backend-dev`, prepared for the Windows transfer.
The original directory had no Git repository. Its 196 source files were copied
without changing them; only these handoff documents were added.

Excluded: virtualenv, runtime caches/logs/PIDs, local `.env` except checked
placeholder examples, storage/test-storage, TLS directory/private keys, all
database dumps and all third-party school-boundary research payloads.
The transfer manifest records the snapshot commit and contract SHA256.
No production deploy, database write, service restart or account/Credit change
is performed by creating or publishing this branch.
