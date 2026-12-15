# PropTx/AMP Data Dictionary

Generated from local JSON files `/tmp/opencode/proptx_metadata.json` and `/tmp/opencode/proptx_lookups.json`.

No tokens, credentials, or listing payloads are included.

## Files

- `entities.md` - human-readable entity/field tables
- `fields.csv` - complete field dictionary (all entities/fields)
- `lookups.csv` - fetched lookup values
- `lookup-coverage.md` - referenced lookup names and fetch coverage

## Summary

- Entities: 14
- Fields: 872
- Lookup values fetched: 6527
- Lookup names fetched: 151
- Lookup names referenced by metadata: 158
- Referenced lookups missing fetched values: 7

## Regenerate

Local JSON files:

```bash
.venv/bin/python scripts/generate_proptx_docs.py \
  --metadata /tmp/opencode/proptx_metadata.json \
  --lookups /tmp/opencode/proptx_lookups.json \
  --out docs/proptx
```

Database metadata/lookups:

```bash
./deploy/run_python.sh scripts/generate_proptx_docs.py --from-db --out docs/proptx-db
```
