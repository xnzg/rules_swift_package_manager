"""Unification of SwiftPM trait selections across a dependency graph \
(SE-0450).

SwiftPM enables a package's traits by unioning the selections of every
package that depends upon it (see `Workspace+Traits.swift` in
swift-package-manager). A dependent that does not declare a `traits:`
selection contributes the package's default traits; a dependent that does
declare one contributes exactly the named traits, where the special name
`default` re-includes the default set. Each requested trait entry may carry a
condition that gates it on traits enabled for the requesting package.
"""

load(":pkginfos.bzl", "pkginfos")

_DEFAULT_TRAIT_NAME = "default"

# A generous iteration bound for the fixed-point loop. Trait enablement is
# monotone, so the loop stabilizes after at most one round per enabled trait.
_MAX_ITERATIONS = range(1, 100)

def _requested_names(trait_requests, requester_enabled):
    """Evaluate a raw trait request list against the requester's traits.

    Args:
        trait_requests: A `list` of trait entries (each a `dict` with a
            `name` and an optional `condition`), or `None` when the requester
            declared no selection.
        requester_enabled: A `dict` whose keys are the trait names enabled
            for the requesting package.

    Returns:
        A `list` of requested trait names.
    """
    if trait_requests == None:
        return [_DEFAULT_TRAIT_NAME]
    names = []
    for request in trait_requests:
        condition = request.get("condition")
        condition_traits = condition.get("traits", []) if condition else []
        satisfied = True
        for trait_name in condition_traits:
            if trait_name not in requester_enabled:
                satisfied = False
                break
        if satisfied:
            names.append(request["name"])
    return names

def _apply_request(enabled, dep_identity, dep_dump, names):
    changed = dep_identity not in enabled
    dep_enabled = enabled.setdefault(dep_identity, {})
    for trait_name in pkginfos.resolve_traits_from_dump_manifest(dep_dump, names):
        if trait_name not in dep_enabled:
            dep_enabled[trait_name] = True
            changed = True
    return changed

def _unify(root_trait_requests, root_enabled_traits, dumps_by_identity):
    """Compute the enabled traits for every package in a dependency graph.

    Args:
        root_trait_requests: A `dict` mapping dependency identities to the
            raw trait request list declared by the root package, with `None`
            meaning the root declared no selection.
        root_enabled_traits: A `list` of trait names enabled for the root
            package itself.
        dumps_by_identity: A `dict` mapping package identities to their
            parsed dump JSON manifests.

    Returns:
        A `dict` mapping each identity in `dumps_by_identity` to the sorted
        `list` of enabled trait names for that package.
    """
    root_enabled = {name: True for name in root_enabled_traits}
    enabled = {}
    for _iteration in _MAX_ITERATIONS:
        changed = False
        for dep_identity, trait_requests in root_trait_requests.items():
            dep_dump = dumps_by_identity.get(dep_identity)
            if dep_dump == None:
                continue
            names = _requested_names(trait_requests, root_enabled)
            if _apply_request(enabled, dep_identity, dep_dump, names):
                changed = True
        for identity, dump in dumps_by_identity.items():
            requester_enabled = enabled.get(identity, {})
            for dep in dump.get("dependencies", []):
                dep_list = (
                    dep.get("sourceControl") or
                    dep.get("fileSystem") or
                    dep.get("registry")
                )
                if not dep_list:
                    continue
                dep_map = dep_list[0]
                dep_identity = dep_map["identity"]
                dep_dump = dumps_by_identity.get(dep_identity)
                if dep_dump == None:
                    continue
                names = _requested_names(
                    dep_map.get("traits"),
                    requester_enabled,
                )
                if _apply_request(enabled, dep_identity, dep_dump, names):
                    changed = True
        if not changed:
            break

    result = {}
    for identity, dump in dumps_by_identity.items():
        dep_enabled = enabled.get(identity)
        if dep_enabled == None:
            result[identity] = pkginfos.enabled_traits_from_dump_manifest(dump)
        else:
            result[identity] = sorted(dep_enabled.keys())
    return result

trait_unification = struct(
    unify = _unify,
)
