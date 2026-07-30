"""Implementation for the `swift_package_manifest` repository rule."""

load("@bazel_skylib//lib:dicts.bzl", "dicts")
load("@bazel_tools//tools/build_defs/repo:git_worker.bzl", "git_repo")
load("@bazel_tools//tools/build_defs/repo:utils.bzl", "patch")
load(":pkginfos.bzl", "pkginfos")
load(":repo_rules.bzl", "repo_rules")

def _swift_package_manifest_impl(repository_ctx):
    directory = str(repository_ctx.path("."))
    env = repo_rules.get_exec_env(repository_ctx)
    repo_rules.check_spm_version(repository_ctx, env = env)

    git_repo(repository_ctx, directory)
    patch(repository_ctx)
    repo_rules.remove_bazel_files(repository_ctx, directory)
    repo_rules.remove_swift_version_file(repository_ctx, directory)

    # Writes the parsed manifest to `dump.json` in the repository root.
    pkginfos.get_dump_manifest(
        repository_ctx,
        env = env,
        working_directory = directory,
    )
    repository_ctx.delete(repository_ctx.path(".git"))
    repository_ctx.file(
        "BUILD.bazel",
        content = """exports_files(["dump.json"])""",
        executable = False,
    )
    if hasattr(repository_ctx, "repo_metadata") and repository_ctx.attr.commit:
        return repository_ctx.repo_metadata(reproducible = True)
    return None

_GIT_ATTRS = {
    "branch": attr.string(),
    "commit": attr.string(),
    "init_submodules": attr.bool(default = False),
    "recursive_init_submodules": attr.bool(default = True),
    "remote": attr.string(mandatory = True),
    "shallow_since": attr.string(),
    "tag": attr.string(),
    "verbose": attr.bool(default = False),
}

_PATCH_ATTRS = {
    "patch_args": attr.string_list(default = ["-p0"]),
    "patch_cmds": attr.string_list(default = []),
    "patch_cmds_win": attr.string_list(default = []),
    "patch_tool": attr.string(default = ""),
    "patches": attr.label_list(default = []),
}

swift_package_manifest = repository_rule(
    implementation = _swift_package_manifest_impl,
    attrs = dicts.add(
        _GIT_ATTRS,
        _PATCH_ATTRS,
        repo_rules.env_attrs,
    ),
    doc = """\
Downloads a Swift package and publishes its parsed manifest as `dump.json` \
so that trait selections it declares on its dependencies can be honored \
without generating build files for it.\
""",
)
