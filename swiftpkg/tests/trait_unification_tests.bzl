"""Tests for the `trait_unification` module."""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load("//swiftpkg/internal:trait_unification.bzl", "trait_unification")

def _dump(name, traits = None, dependencies = None):
    dump = {"name": name}
    if traits != None:
        dump["traits"] = traits
    if dependencies != None:
        dump["dependencies"] = [
            {"sourceControl": [{
                "identity": identity,
                "traits": requests,
            } if requests != _NO_SELECTION else {
                "identity": identity,
            }]}
            for (identity, requests) in dependencies
        ]
    return dump

_NO_SELECTION = "no_selection"

def _unify_test(ctx):
    env = unittest.begin(ctx)

    tests = [
        struct(
            msg = "root selection replaces defaults",
            root_requests = {"pkg": [{"name": "Foo"}]},
            dumps = {
                "pkg": _dump("pkg", traits = [
                    {"enabledTraits": ["Bar"], "name": "default"},
                    {"name": "Foo"},
                    {"name": "Bar"},
                ]),
            },
            exp = {"pkg": ["Foo"]},
        ),
        struct(
            msg = "root selection with default sentinel keeps defaults",
            root_requests = {"pkg": [{"name": "Foo"}, {"name": "default"}]},
            dumps = {
                "pkg": _dump("pkg", traits = [
                    {"enabledTraits": ["Bar"], "name": "default"},
                    {"name": "Foo"},
                    {"name": "Bar"},
                ]),
            },
            exp = {"pkg": ["Bar", "Foo"]},
        ),
        struct(
            msg = "empty selection from the only dependent disables all traits",
            root_requests = {"mid": None},
            dumps = {
                "leaf": _dump("leaf", traits = [
                    {"enabledTraits": ["JSON"], "name": "default"},
                    {"name": "JSON"},
                ]),
                "mid": _dump("mid", dependencies = [("leaf", [])]),
            },
            exp = {"leaf": [], "mid": []},
        ),
        struct(
            msg = "defaults from one dependent union with another's selection",
            root_requests = {"a": None, "b": None},
            dumps = {
                "a": _dump("a", dependencies = [("leaf", [{"name": "Extra"}])]),
                "b": _dump("b", dependencies = [("leaf", _NO_SELECTION)]),
                "leaf": _dump("leaf", traits = [
                    {"enabledTraits": ["Base"], "name": "default"},
                    {"name": "Base"},
                    {"name": "Extra"},
                ]),
            },
            exp = {"a": [], "b": [], "leaf": ["Base", "Extra"]},
        ),
        struct(
            msg = "requested trait enables its transitive traits",
            root_requests = {"pkg": [{"name": "Reloading"}]},
            dumps = {
                "pkg": _dump("pkg", traits = [
                    {"enabledTraits": [], "name": "default"},
                    {"enabledTraits": ["Logging"], "name": "Reloading"},
                    {"name": "Logging"},
                ]),
            },
            exp = {"pkg": ["Logging", "Reloading"]},
        ),
        struct(
            msg = "conditional request honored when dependent trait enabled",
            root_requests = {"mid": [{"name": "Feature"}]},
            dumps = {
                "leaf": _dump("leaf", traits = [
                    {"enabledTraits": [], "name": "default"},
                    {"name": "Extra"},
                ]),
                "mid": _dump(
                    "mid",
                    traits = [
                        {"enabledTraits": [], "name": "default"},
                        {"name": "Feature"},
                    ],
                    dependencies = [("leaf", [{
                        "condition": {"traits": ["Feature"]},
                        "name": "Extra",
                    }])],
                ),
            },
            exp = {"leaf": ["Extra"], "mid": ["Feature"]},
        ),
        struct(
            msg = "conditional request dropped when dependent trait disabled",
            root_requests = {"mid": None},
            dumps = {
                "leaf": _dump("leaf", traits = [
                    {"enabledTraits": [], "name": "default"},
                    {"name": "Extra"},
                ]),
                "mid": _dump(
                    "mid",
                    traits = [
                        {"enabledTraits": [], "name": "default"},
                        {"name": "Feature"},
                    ],
                    dependencies = [("leaf", [{
                        "condition": {"traits": ["Feature"]},
                        "name": "Extra",
                    }])],
                ),
            },
            exp = {"leaf": [], "mid": []},
        ),
        struct(
            msg = "package without dependents keeps its default traits",
            root_requests = {},
            dumps = {
                "orphan": _dump("orphan", traits = [
                    {"enabledTraits": ["Foo"], "name": "default"},
                    {"name": "Foo"},
                ]),
            },
            exp = {"orphan": ["Foo"]},
        ),
        struct(
            msg = "package without traits resolves to empty",
            root_requests = {"pkg": None},
            dumps = {"pkg": _dump("pkg")},
            exp = {"pkg": []},
        ),
    ]

    for t in tests:
        actual = trait_unification.unify(
            root_trait_requests = t.root_requests,
            root_enabled_traits = getattr(t, "root_enabled", []),
            dumps_by_identity = t.dumps,
        )
        asserts.equals(env, t.exp, actual, t.msg)

    return unittest.end(env)

unify_test = unittest.make(_unify_test)

# MARK: - Test Suite

def trait_unification_test_suite():
    return unittest.suite(
        "trait_unification_tests",
        unify_test,
    )
