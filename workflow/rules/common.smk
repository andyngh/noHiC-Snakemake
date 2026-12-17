#------------------------------------------------------------------------------#
#     Helper functions shared by the noHiC Snakefiles                          #
#------------------------------------------------------------------------------#

import os
import re
import math
from snakemake.exceptions import WorkflowError

#==============================================================================#
#     A. Used by every sub-workflow (*.c.smk)                                  #
#==============================================================================#

# Read an optional config key: an empty or missing key gives the default.
def opt(key, default=None, cast=None):
    value = config.get(key, None)
    if value is None or (isinstance(value, str) and value.strip() == ""):
        return default
    return cast(value) if cast else value

#==============================================================================#
#     B. Used by nohic-eval.slurm.c.smk (SLURM resources)                      #
#==============================================================================#

def _memory_to_mb(memory):
    """Convert a memory setting given in MB or GB into MB.

    Accepted forms: 32000, "32000", "32000M", "32000MB", "32G", "32GB"
    (case insensitive). A plain number is read as MB.
    """
    value = str(memory).strip().upper().replace(" ", "")
    if value.endswith("B"):            # "32GB" -> "32G", "32000MB" -> "32000M"
        value = value[:-1]
    if value.endswith("G"):
        return int(round(float(value[:-1]) * 1000))
    if value.endswith("M"):
        return int(round(float(value[:-1])))
    return int(round(float(value)))


def _walltime_to_minutes(wall_time):
    """Convert a wall time setting into minutes.

    Accepted forms: 120, "120", "120M" (minutes), "4H", "2D"
    (case insensitive). A plain number is read as minutes.
    """
    value = str(wall_time).strip().upper().replace(" ", "")
    if value.endswith("D"):
        return int(round(float(value[:-1]) * 24 * 60))
    if value.endswith("H"):
        return int(round(float(value[:-1]) * 60))
    if value.endswith("M"):
        return int(round(float(value[:-1])))
    return int(round(float(value)))


def cluster_resources(rule_name):
    """Memory, partition, account and wall time for a queued rule.

    Returns an empty dict when "use_slurm" is not enabled, which leaves the
    rules unconstrained for local execution.
    """
    if not USE_SLURM:
        return {}

    settings = dict(_SLURM_DEFAULT)
    # An empty per-rule field falls back to the value given in "default".
    for key, value in (_SLURM_RULES.get(rule_name) or {}).items():
        if str(value).strip():
            settings[key] = value

    resources = {"mpi": ""}
    if str(settings.get("memory", "")).strip():
        resources["mem_mb"] = _memory_to_mb(settings["memory"])
    if str(settings.get("partition", "")).strip():
        resources["slurm_partition"] = str(settings["partition"]).strip()
    if str(settings.get("account", "")).strip():
        resources["slurm_account"] = str(settings["account"]).strip()
    if str(settings.get("wall_time", "")).strip():
        resources["runtime"] = _walltime_to_minutes(settings["wall_time"])

    return resources


#==============================================================================#
#     C. Used by the master Snakefile                                          #
#==============================================================================#

#---- C1. used to read the command-line arguments ("Default config & command-line arguments") ----#

def _get(d, path):
    '''_get(_DEFAULTS, ("global", "reads")) -> _DEFAULTS["global"]["reads"]'''
    for _p in path:
        d = d[_p]
    return d

def _set(d, path, value):
    '''_set(_DEFAULTS, ("global", "reads"), "x.fq.gz") -> _DEFAULTS["global"]["reads"] = "x.fq.gz"'''
    for _p in path[:-1]:
        d = d[_p]
    d[path[-1]] = value

def _as_default_type(value, default, arg):
    '''
    Give an argument the type of its default value in config/nohic.yaml.
      - text key   (default "PREFIX", "yes"):  pk_prefix=123 -> "123"
      - whole-number key (default 29):         pk_k=31 -> 31, pk_k=31.0 -> 31
                                               pk_k=31.5 / abc / True / inf -> error
      - decimal key (default 0.5):             x=1 -> 1.0, x=abc / True / nan -> error
    '''
    # Text keys: always keep the value as text.
    # (bool is checked first because Python counts True/False as ints.)
    if isinstance(default, bool) or not isinstance(default, (int, float)):
        return str(value)

    _kind = "a whole number" if isinstance(default, int) else "a number"
    _error = WorkflowError(f"ERROR: {arg} needs {_kind} (default: {default}). Got: {value}")

    # True/False would silently become 1/0 -> not accepted for a number key.
    if isinstance(value, bool):
        raise _error
    try:
        _number = float(value)
    except (TypeError, ValueError):
        raise _error
    if not math.isfinite(_number):              # inf, nan
        raise _error

    if isinstance(default, int):
        if isinstance(value, int):              # already a whole number: return as is
            return value
        if not _number.is_integer():            # 31.5 would be cut down to 31 -> error
            raise _error
        return int(_number)                     # 31.0 -> 31
    return _number

#---- C2. used by the help message ----#

def _yaml_comments(yaml_file):
    '''
    Map every key path of a YAML file to the comment written after it on the same
    line, e.g. ("refpick", "kmer_length") -> "set the kmer length (bp) (int)".
    PyYAML drops comments, so the file is read line by line and the indentation
    tells which section a key belongs to.
    '''
    _comments, _stack = {}, []          # _stack: (indent, key) of the sections we are in
    with open(yaml_file) as _fh:
        for _line in _fh:
            _m = re.match(r"^(\s*)([A-Za-z0-9_.-]+):(.*)$", _line.rstrip("\n"))
            if not _m or _line.lstrip().startswith("#"):
                continue
            _indent, _key, _rest = len(_m.group(1)), _m.group(2), _m.group(3)
            while _stack and _stack[-1][0] >= _indent:      # we left a section
                _stack.pop()
            # the comment starts at the first "#" that is not inside quotes
            _quote, _comment = None, ""
            for _i, _ch in enumerate(_rest):
                if _ch in "\"'":
                    _quote = None if _quote == _ch else (_quote or _ch)
                elif _ch == "#" and _quote is None:
                    _comment = _rest[_i + 1:].strip()
                    break
            _comments[tuple(_k for _, _k in _stack) + (_key,)] = _comment
            _stack.append((_indent, _key))
    return _comments

def _type_name(value):
    if isinstance(value, bool):
        return "yes/no"
    if isinstance(value, int):
        return "int"
    if isinstance(value, float):
        return "float"
    return "text"

#---- C3. Helper functions for checking switches, empty keys, sub-workflow files, and local rules ----#

def _run(stage: str):
    '''
    Take the switch value (yes/no) of an assembly stage in the _stages dict.
    If the switch value is not "yes", "y", "1", "true", or "on" return False.
    If a stage in the yaml file is deleted, the default switch of "no" is taken.
    '''
    return str(_stages.get(stage, "no")).strip().lower() in ("yes", "y", "1", "true", "on")

def _is_empty(v):
    '''
    This function is to check if a key in the yaml config file is empty.
    '''
    return v is None or (isinstance(v, str) and v.strip() == "")

def _check_switch(value, obj):
    '''
    This function returns True if a switch in a config file is "yes" and False if it is "no".
    '''
    switch = str(value).strip().lower()
    if switch in {"yes", "y", "1", "on", "true"}:
        return True
    if switch in {"no", "n", "0", "off", "false"}:
        return False
    raise WorkflowError(f"ERROR: {obj} needs the value of 'yes' or 'no'. Got: {switch} !")

def _smk(stage: str):
    '''
    Return the path to the .smk file of a sub-workflow and check that the file is there.
    '''
    _path = os.path.join(RULES_DIR, SUB_SNAKEFILES[stage])
    if not os.path.exists(_path):
        raise WorkflowError(f"ERROR: the .smk file of the stage '{stage}' was not found at: {_path}")
    return _path

def _run_locally(prefix: str):
    '''
    Mark every rule imported from a sub-workflow as a local rule, so that it runs on
    the machine that runs this Snakefile instead of being submitted as its own
    cluster job when snakemake is started with "--executor slurm".
    Only nohic-eval is set up for SLURM (see "use_slurm" in its config section).
    '''
    _rules = [r.name for r in workflow.rules if r.name.startswith(f"{prefix}_")]
    if _rules:
        workflow.localrules(*_rules)

#---- C4. Helper functions for defining the final targets of the sub-workflows ----#

def _refpick_target():
    if _check_switch(CFG["refpick"]["patch_synref"], "refpick: patched_synref: "):
        _patched_synref = f"{CFG['refpick']['kmc_out_dir']}/{CFG['refpick']['prefix']}.synref.patched.fasta"
        return _patched_synref

    _synref = f"{CFG['refpick']['kmc_out_dir']}/{CFG['refpick']['prefix']}.synref.fa"
    return _synref

def _refpolish_target():
    # normalised the same way as in nohic-refpolish.c.smk, so that both agree on the file name
    if str(CFG["refpolish"]["polish_tool"]).strip().lower() == "hypo":
        _polished_ref = f"{CFG['refpolish']['out_dir']}/{CFG['refpolish']['prefix']}.hypo.fasta"
        return _polished_ref
    _polished_ref = f"{CFG['refpolish']['out_dir']}/{CFG['refpolish']['prefix']}.racon.fasta"
    return _polished_ref

def _clean_target():
    _contig_file = CFG["clean"]["contig_assembly"]
    _sample = re.sub(r"\.(fa|fasta|fna)$", "", os.path.basename(_contig_file))
    _clean_asm = f"{CFG['clean']['out_dir']}/4_assembly_decontamination/{_sample}.pure.fa"
    return _clean_asm

def _asm_target():
    _out_dir, _prefix = CFG["asm"]["out_dir"], CFG["asm"]["out_prefix"]
    _name = _prefix
    if _check_switch(CFG["asm"]["run_craq"], "asm: run_craq: "):
        _name += ".craq"
    if _check_switch(CFG["asm"]["run_inspector"], "asm: run_inspector: "):
        _name += ".inspector"
    if _check_switch(CFG["asm"]["run_ragtag_correct"], "asm: run_ragtag_correct"):
        _name += ".rt_corr"
    _name += ".scf"
    if _check_switch(CFG["asm"]["run_gap_closing"], "asm: run_gap_closing: "):
        _final_asm = f"{_out_dir}/5_Gap_closing/{_name}.tgs.fa"
    else:
        _final_asm = f"{_out_dir}/4_Scaffolding/{_name}.fa"
    return _final_asm

def _eval_target():
    _compl_marker = f"{CFG['eval']['out_dir']}/pipeline.done"
    return _compl_marker
