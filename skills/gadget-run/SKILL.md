---
name: gadget-run
description: Run long gadget3 jobs safely — full model runs, reweighting, jitter, retro, leave-out, profiles and projections, and slow Quarto renders — detached in a screen session on a server or locally with a log in logs/, with run variants via _RUN_WITH.R, core and memory limits, and the TMB/R compile caches. Use when a gadget run will take more than a few minutes or must survive a closed session.
---

<!-- pack-resources:start -->
**Pack resources:** the `gadget-wise` root is `~/.gadget-wise/config.json` → `gadget_wise_path`, else `~/.fiskwise/config.json` →
`components.gadget-wise.path`, else the checkout containing this skill. Paths such as `knowledge/`
and `project-template/` are relative to that root, never `../../` from a skills folder; resolve
links that leave this skill's folder against the source skill there. Use absolute paths.
<!-- pack-resources:end -->

# Run long gadget jobs

## Before starting

- Review the code that will run (r-code-style) and the run options; one run per model folder at a time.
- Choose cores by memory: each forked optimisation holds a copy of the model. Start with
  `ncores` ≤ physical cores − 1 and watch memory on the first run. Windows: `ncores <- 1`.
- Compile once before forking (the templates call `g3_tmb_adfun()` first), otherwise parallel
  workers compile the same model at once.

## Run detached with a log

IMR format, from the project root. Fill placeholders such as `<stock>`, `<project>` and `<base_dir>` with plain names (letters, digits, `_`, `-`, and `/` in paths); never paste user text containing quotes, `$`, `;` or backticks into these commands.

The project's `run_logged.sh` writes `logs/<label>-<timestamp>.log` with the host, commit and
exit status, and exits with the job's status. It replaces `screen -L -Logfile`, which older
macOS `screen` versions lack.

```bash
cd <project>
screen -dmS <stock>_run ./run_logged.sh <base_dir> Rscript -e 'source("_RUN_THE_MODEL.R", echo = TRUE)'
```

Variants without editing the master script:

```bash
screen -dmS <stock>_M03 ./run_logged.sh 20261030_model_M03 Rscript run_scripts/_RUN_WITH.R 'base_dir <- "20261030_model_M03"' 'run_retro <- TRUE'
```

Icelandic format: `./run_logged.sh <label> Rscript -e 'source("00-setup/setup.R", echo = TRUE)'`
the same way. Without screen: `nohup ./run_logged.sh <label> <command> < /dev/null > /dev/null 2>&1 &`.
In a project scaffolded before `run_logged.sh` existed, copy it from the pack's
`project-template/common/`.

On servers whose module system is stripped by screen, run
`screen -dmS <name> bash -lc 'module reload >/dev/null 2>&1; ./run_logged.sh <label> <command>'`. Tell the user the session name and the log path; reattach with `screen -r <name>`,
detach with Ctrl-a d. Do not poll in a loop: check the log when asked or when the run should be done.

## Caches

`gadget3_tmb_work_dir/` (compiled TMB) and `gadget3_r_work_dir/` (R model code) are set in
`00_run_first.R` (`options(gadget3.tmb.work_dir = , gadget3.r.work_dir = )`). Delete them after a
gadget3/TMB upgrade or when compiled code looks stale.

## Renders

Quarto documents that load model folders are fast; documents that refit are not. Render detached the
same way with `quarto render docs/<type>/<file>.qmd` and a log; follow wise-writing's rendering
rules (code review first, cache toggles).

## After the run

Check the end of the log for "Finished" and the convergence message, the model folder's
`session/run_times.txt`, and warnings (parameters at bounds, non-finite gradients). Record the run in
`ai/memory/` (what, why, outcome).
