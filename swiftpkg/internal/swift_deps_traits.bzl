"""Implementation for the `swift_deps_traits` repository rule."""

load(":trait_unification.bzl", "trait_unification")

def _swift_deps_traits_impl(repository_ctx):
    dumps_by_identity = {}
    for label, identity in repository_ctx.attr.manifests.items():
        dumps_by_identity[identity] = json.decode(
            repository_ctx.read(label),
        )
    resolved = trait_unification.unify(
        root_trait_requests = json.decode(
            repository_ctx.attr.root_trait_requests_json,
        ),
        root_enabled_traits = repository_ctx.attr.root_enabled_traits,
        dumps_by_identity = dumps_by_identity,
    )
    repository_ctx.file(
        "traits.json",
        content = json.encode_indent(resolved, indent = "  "),
        executable = False,
    )
    repository_ctx.file(
        "BUILD.bazel",
        content = """exports_files(["traits.json"])""",
        executable = False,
    )

swift_deps_traits = repository_rule(
    implementation = _swift_deps_traits_impl,
    attrs = {
        "manifests": attr.label_keyed_string_dict(
            allow_files = True,
            doc = """\
A mapping of dump JSON manifest files to the package identity they describe.\
""",
        ),
        "root_enabled_traits": attr.string_list(
            doc = "The trait names enabled for the root package.",
        ),
        "root_trait_requests_json": attr.string(
            default = "{}",
            doc = """\
JSON encoding of the trait selections that the root package declares on its \
dependencies, keyed by dependency identity. A `null` value records that the \
root declared no selection for that dependency.\
""",
        ),
    },
    doc = """\
Computes the enabled traits for every Swift package in a dependency graph by \
unioning the trait selections of all of its dependents (SE-0450), and \
publishes the result as `traits.json`.\
""",
)
