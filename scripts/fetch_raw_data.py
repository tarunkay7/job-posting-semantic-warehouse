"""Download the raw job-posting parquet files into data/raw/ (re-running skips existing files).

Needs the GitHub CLI, logged in: `gh auth login`. Run from the repo root.
"""
import subprocess

subprocess.run(
    ["gh", "release", "download", "dataset-v1", "-R", "lukebarousse/dbt_Analytics_Engineering_Course",
     "-p", "raw_job_*.parquet", "-D", "data/raw", "--skip-existing"],
    check=True,
)
