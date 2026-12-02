# Runs

One line per submitted job. Run dirs: /scratch/v46/nc3020/gfd-explainer/runs/<date>-<slug>/ (see run.yaml there).
Kept results: /g/data/v46/nc3020/gfd-explainer/.

| date | slug | job id | queue | sha | key params | status | notes |
|------|------|--------|-------|-----|------------|--------|-------|
| 2026-12-02 | setup-env | 185726451.gadi-pbs | copyq | ea769e6+dirty | — | cancelled | qdel: no JULIA_CPU_TARGET; superseded by setup-env-2 |
| 2026-12-02 | sphere-yinyang-proto | 185726525.gadi-pbs | normal | d754feb | RES=0.5 C=10 H=1000 NU=1000 IC=bump DAYS=60 | cancelled | qdel before start; superseded by sphere-yinyang-proto-2 |
| 2026-12-02 | setup-env-2 | 185726704.gadi-pbs | copyq | 07c5f7a | JULIA_CPU_TARGET set | done (0.07 SU) | env OK; REPL stdlib precompile errors are harmless |
| 2026-12-02 | sphere-yinyang-proto-2 | 185726705.gadi-pbs | normalsr | 07c5f7a | RES=0.5 C=10 H=1000 NU=1000 IC=bump DAYS=60 | cancelled | qdel before start: moved to expresssr as sphere-yinyang-proto-3 |
| 2026-12-02 | sphere-yinyang-proto-3 | 185726986.gadi-pbs | expresssr | f89f518 | RES=0.5 C=10 H=1000 NU=1000 IC=bump DAYS=60 | failed | remapped_field(η): vertical size mismatch (η on top face) |
| 2026-12-02 | sphere-yinyang-proto-4 | 185727731.gadi-pbs | expresssr | 4e6136c | RES=0.5 C=10 H=1000 NU=1000 IC=bump DAYS=60 | failed | KernelFunctionOperation over windowed η: index intersection error |
