# Contributing to noHiC-Snakemake

Hi! Thanks for stopping by! noHiC started as a pipeline for my own sorghum assemblies in my PhD project.
This is my first ever Snakemake pipeline, so I'm always happy to hear from people with new ideas for improving noHiC.
I would appreciate any feedback, whether it's a bug report, a question, or an idea for a bigger feature.

## For Questions

Most problems that I've encountered are listed in the
[Troubleshooting](README.md#troubleshooting) table in the README. The command-line arguments that set the config keys are
explained in [`config/README.md`](config/README.md). You can also print the help message:

```bash
snakemake -s /path/to/noHiC-Snakemake/workflow/Snakefile --config help=yes
```

If none of that helps, do not hesitate to open an [issue](https://github.com/andyngh/noHiC-Snakemake/issues).
I would be glad to answer your questions.

## For Bugs

Please first have a quick check that you're on the latest noHiC release.
When you open an issue, please also include:

- the noHiC release tag and your Snakemake version,
- the full command that you executed,
- some information about your data (e.g., sequencing platform, coverage, species, and genome size),
- the failed stage (or rule), its log file, and the main Snakemake log file.

## For New Ideas

Please open an issue or send me an email (anhn3108972@gmail.com).

## Setting up for Development

Please fork the repo first, clone your fork, and then make a branch as follows:

```bash
git clone https://github.com/<your_username>/noHiC-Snakemake.git
cd noHiC-Snakemake
git checkout -b feat/my-change
# Only needed for real runs
chmod +x ./env_setup.sh
./env_setup.sh
```

Before pushing, please run a dry run as follows:

```bash
cd .test
bash setup.sh
snakemake --snakefile ../workflow/Snakefile \
          --configfile config/nohic.yaml \
          --workflow-profile none \
          --dry-run --cores 2
```

The dry run should build 44 jobs. If your change adds or removes
rules, please update that number in `.test/README.md`.

Please keep in mind that the dry run only checks that the workflow is organized
correctly. It can't tell whether the tools are executed correctly. If you
changed the rules, please also run the affected stages on the *A. thaliana* example dataset and tell me how things went in the PR.

(Please note that `snakemake --lint` will warn that the rules have no conda environments or containers.
This is expected, because noHiC runs all rules in a shared, pre-built conda environment.)

## Some Information about noHiC's Structure

**Packed pre-built environment:** There are no `conda:` or `container:` directives in the
rules. noHiC's rules run inside a main pre-built conda environment, which `env_setup.sh` downloads from Zenodo.
Compleasm has its own environment next to the noHiC environment. Therefore, please don't add per-rule
environments. If your change needs a new tool or a different version, please just tell me in
the PR, and I'll rebuild the environment and upload it to Zenodo.

**Snakefile organization:** `workflow/Snakefile` is the master workflow that reads the
command-line arguments, imports the sub-pipelines (`nohic-refpick`, `nohic-refpolish`, `nohic-clean`, `nohic-asm`, and `nohic-eval`),
and chains them. Each stage has its own `*.c.smk` file that must be in `workflow/rules/`, since the master Snakefile finds them through `workflow.basedir`.

**Conventions for Rule Writing:** Please follow the conventions below when writing new rules:

- each rule should write a `.log` file with the exact command,
- tools in a new rule should take paths, threads, and memory from the config (`config/nohic.yaml`),
- large intermediate files should be marked with `temp()`, so that Snakemake deletes them once no later rule needs them,
- please use the numbered output directory format (`1_CRAQ/`, `2_Inspector/`, …),
- if a step is optional, please give it a `yes`/`no` switch.

**Conventions for Adding New Config Keys:**

A new config key has to be added in the following places:

- the config file `config/nohic.yaml` (with default values for optional keys and `""` for mandatory user-specified or chained keys),
- the list of legal command-line arguments (i.e., `ARGS` at the beginning of the master Snakefile),
- the help message,
- the mandatory key check (`REQUIRED`, section 4 of the master Snakefile), if the key is mandatory,
- `config/README.md`,
- `.test/config/nohic.yaml`.

If your change affects the outputs of a stage, please also update the output tables in
[`workflow/rules/README.md`](workflow/rules/README.md).

## Notes on Linting
 
You can run Snakemake's linter on the smoke-test setup as follows:
 
```bash
cd .test
bash setup.sh
snakemake --snakefile ../workflow/Snakefile \
          --configfile config/nohic.yaml \
          --workflow-profile none \
          --lint
```

noHiC, by design, will always gets the lint errors listed below (i.e., you can ignore all of them).
  
- **`Absolute path "/^>/d" in line …`** (also `"/^[[:space:]]*$/d"` and `"/^>/ s/#/_/g"`)

These are just the "/" characters in commands. 
 
- **`Param ... is a prefix of input or output file but hardcoded`** 

 This kind of messages appears since noHiC needs a **shared filesystem** to be executed. Specifically, every job activates the environment at `nohic_env_path`. Thus, this path has to be visible on every machine that runs a job. Many tools in noHiC write a whole output directory. Their next rule then has to read that directory directly. For example, `inspector_correct` reads Inspector's results through `-i {params.inspector_out_dir}`. Without a shared filesystem, only declared outputs are passed between jobs.

- **`Specify a conda environment or container for each rule.`**

All noHiC rules run inside the pre-built environments (noHiC and compleasm). Please don't add `conda:` or `container:` directives.

- **`Mixed rules and functions in same snakefile.`**

The master Snakefile contains the functions that read the command-line arguments, check the config, and chain the sub-pipeline. The sub-pipelines are imported as modules, which cannot access functions defined in the master Snakefile. This is the reason why each sub-pipeline's Snakefile (*.c.smk) has its own helper function (`opt()`).

## For Opening a Pull Request (PR)

Please note that one fix or feature per PR is encouraged.

The PR title has to follow [Conventional Commits](https://www.conventionalcommits.org).

| Prefix | Usage | Version bump |
|---|---|---|
| `feat:` | New functionality | minor |
| `fix:` | Bug fixes | patch |
| `docs:` | Documentation only | none |
| `feat!:` / `fix!:` | Breaking changes (e.g., renamed config keys) | major |
| `refactor:`, `perf:`, `test:`, `ci:`, `chore:` | Everything else | none |

Once all checks on your PR are green (the dry run, the config validation, and the PR title check), I'll take a look.
I'm doing this alongside my PhD, so please be patient!

## License

By contributing, you agree that your contributions will be licensed under the project's
[MIT License](LICENSE).
