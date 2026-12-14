# Workflow profiles

A [workflow profile](https://snakemake.readthedocs.io/en/stable/executing/cli.html#profiles)
is a `config.yaml` file holding default command-line arguments for this workflow. Each
subdirectory here is one profile.

| Profile | When it is used | Purposes |
|---|---|---|
| [`default/`](default/config.yaml) | **Automatically**, whenever no `--workflow-profile` is given | Supplies `--configfile config/nohic.yaml` and a few safe defaults for long-running jobs |
| [`slurm/`](slurm/config.yaml) | `snakemake --workflow-profile profiles/slurm` | Same as `default/`, plus the SLURM executor for the evaluation stage |

- **`default/` is not merged with a profile you name explicitly.** `--workflow-profile
  profiles/slurm` *replaces* it. Use `--workflow-profile none` to switch profiles off.
- **A workflow profile is not the place for cluster resources.** In noHiC, the memory,
  partition, account, and wall time of the queued rules are set in the `eval.slurm`
  section of `config/nohic.yaml`. A profile only decides how jobs are executed (executor, job count,
  latency).

## Adding your own SLURM profile

Copy `slurm/` to a directory (e.g., `profiles/slurm_uni_xyz/`) for an
institutional setup, and adjust it there.

Some useful keys that you can use:

```yaml
executor: slurm
jobs: 50                       # Max. number of jobs in the queue at once
cores: 50                      # Cores available to local rules (not submitted to different nodes by `nohic-eval`)
default-resources:
  slurm_partition: "long"      # Applies only to rules that set no partition
  runtime: 1440
latency-wait: 60
keep-going: true
```
