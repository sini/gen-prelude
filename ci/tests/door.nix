# THE DOOR CONSTRUCTS — `checkOptions`, `checkRequired`, `identifierOf`.
#
# `tests` pins what each construct ANSWERS and that every refusal is CATCHABLE (ADR-0025 item 1);
# `testsError` pins which refusal fired and that it names the door first (R6). Each refusal cell
# sits beside an admission cell on the same fixture, so an implementation that refuses everything
# reds the admissions and one that admits everything reds the refusals.
#
# The resolver's verdict is the MEMBER's. The fixture supplies gen-schema's
# verdict: the stamp and every identity-key value equal the candidate's. The cells below pin the
# skeleton around it: the hint locates and never decides, the entry is the answer, and the index
# forces no field but the hint.
{ genPrelude, ... }:
let
  inherit (genPrelude)
    checkGuarded
    checkOptions
    checkRequired
    refusals
    identifierOf
    ;
  refused = v: !(builtins.tryEval (builtins.deepSeq v v)).success;

  entries = {
    igloo = {
      name = "igloo";
      addr = "10.0.0.1";
      note = "n";
      id_hash = "host:1";
      _identityKeys = [ "addr" ];
    };
    # A member whose `name` is not its identifier: the hint misses and the index answers.
    yurt = {
      name = "renamed";
      addr = "10.0.0.2";
      note = "n";
      id_hash = "host:2";
      _identityKeys = [ "addr" ];
    };
  };
  isCanonical =
    entries: v: k:
    let
      c = entries.${k};
    in
    (v.id_hash or null) == c.id_hash && builtins.all (f: v ? ${f} && v.${f} == c.${f}) c._identityKeys;
  hosts = identifierOf { } {
    inherit entries;
    isCanonical = isCanonical entries;
  };
  r = hosts "gen-probe.door";

  # An entry whose identity key is computed THROUGH the resolver of its own registry, from a
  # declaration whose hint MISSES. The index forces every entry's `name` and nothing else, so
  # `cabin`'s own `addr` is not dragged in.
  cyclic =
    let
      es = entries // {
        cabin = {
          name = "cabin";
          addr = es.${rc entries.yurt}.addr + "-c";
          id_hash = "host:3";
          _identityKeys = [ "addr" ];
        };
      };
      rc = identifierOf { } {
        entries = es;
        isCanonical = isCanonical es;
      } "gen-probe.door";
    in
    es.cabin.addr;

  # C2: one registry, two identifiers, one minted node — the shape a federation resolve (B2 arm
  # (a)) would present. `twinA` and `twinB` are two DIFFERENT keys of the SAME registry carrying the
  # same stamp and identity-key value, so a declaration matching one matches both.
  ambiguousEntries = {
    twinA = {
      name = "twin";
      addr = "10.0.0.9";
      id_hash = "host:9";
      _identityKeys = [ "addr" ];
    };
    twinB = {
      name = "twin";
      addr = "10.0.0.9";
      id_hash = "host:9";
      _identityKeys = [ "addr" ];
    };
  };
  ambiguous =
    identifierOf { }
      {
        entries = ambiguousEntries;
        isCanonical = isCanonical ambiguousEntries;
      }
      "gen-probe.door"
      {
        name = "twin";
        addr = "10.0.0.9";
        id_hash = "host:9";
      };
in
{
  flake.tests.door-options = {
    test-accepted-options-pass-through-unchanged = {
      expr = checkOptions "gen-probe.door" [ "a" "b" ] { a = 1; };
      expected = {
        a = 1;
      };
    };
    test-empty-options-pass = {
      expr = checkOptions "gen-probe.door" [ "a" ] { };
      expected = { };
    };
    test-unknown-option-refused-catchably = {
      expr = refused (checkOptions "gen-probe.door" [ "a" ] { colr = 1; });
      expected = true;
    };
    test-non-set-options-refused-catchably = {
      expr = refused (checkOptions "gen-probe.door" [ "a" ] [ "a" ]);
      expected = true;
    };
  };

  flake.tests.door-record = {
    # R5's stated price: a data record is open, so an extra field is admitted and never reported.
    test-extra-field-on-a-record-is-admitted = {
      expr = checkRequired "gen-probe.door" [ "a" ] {
        a = 1;
        colr = 2;
      };
      expected = {
        a = 1;
        colr = 2;
      };
    };
    test-missing-required-field-refused-catchably = {
      expr = refused (checkRequired "gen-probe.door" [ "a" "b" ] { a = 1; });
      expected = true;
    };
    test-non-set-record-refused-catchably = {
      expr = refused (checkRequired "gen-probe.door" [ "a" ] null);
      expected = true;
    };
    # A mixed door: required fields checked open, then the whole set closed.
    test-mixed-door-composes = {
      expr = refused (
        checkOptions "gen-probe.door" [ "a" "b" ] (
          checkRequired "gen-probe.door" [ "a" ] {
            a = 1;
            colr = 1;
          }
        )
      );
      expected = true;
    };
  };

  # `checkGuarded`: a record field is refused BY NAME when it
  # collides with a sibling options step's own declared names; every other field keeps R5's
  # unchanged width subtyping (cell G10-ctl at the unit level, mirrored here).
  flake.tests.door-guarded = {
    test-guarded-name-refused-catchably = {
      expr = refused (
        checkGuarded "gen-probe.door" "gen-probe.options" [ "exclusive" ] {
          rules = [ ];
          exclusive = true;
        }
      );
      expected = true;
    };
    test-unrelated-field-admitted-unchanged = {
      expr = checkGuarded "gen-probe.door" "gen-probe.options" [ "exclusive" ] {
        rules = [ ];
        colr = 1;
      };
      expected = {
        rules = [ ];
        colr = 1;
      };
    };
    test-empty-guarded-names-admits-everything = {
      expr = checkGuarded "gen-probe.door" "gen-probe.options" [ ] {
        rules = [ ];
        colr = 1;
      };
      expected = {
        rules = [ ];
        colr = 1;
      };
    };
    # Composed with checkRequired, as mkDoor wires it: a missing required field still refuses.
    test-composes-with-checkRequired = {
      expr = refused (
        checkGuarded "gen-probe.door" "gen-probe.options" [ "exclusive" ] (
          checkRequired "gen-probe.door" [ "rules" ] { exclusive = true; }
        )
      );
      expected = true;
    };
  };

  flake.tests.door-identifierOf = {
    # The reference resolver is published as `identifierOf` alone: the old name `resolve` is gone,
    # with no alias and no tombstone.
    test-identifierOf-is-the-only-name = {
      expr = {
        identifierOf = genPrelude ? identifierOf;
        resolve = genPrelude ? resolve;
      };
      expected = {
        identifierOf = true;
        resolve = false;
      };
    };
    test-identifier-resolves-to-itself = {
      expr = r "igloo";
      expected = "igloo";
    };
    test-unknown-identifier-refused-catchably = {
      expr = refused (r "nope");
      expected = true;
    };
    # An identifier is a string, so an int is the wrong form.
    test-int-identifier-refused-catchably = {
      expr = refused (r 1);
      expected = true;
    };
    test-lambda-refused-catchably = {
      expr = refused (r (x: x));
      expected = true;
    };
    test-member-resolves-to-its-identifier = {
      expr = r entries.igloo;
      expected = "igloo";
    };
    test-renamed-member-resolves-through-the-index = {
      expr = r entries.yurt;
      expected = "yurt";
    };
    # A field outside the identity keys does not move the member: the value resolves to the entry,
    # and the door serves the entry rather than the value it was handed.
    test-non-key-edit-resolves-to-the-entry = {
      expr = entries.${r (entries.igloo // { note = "x"; })}.note;
      expected = "n";
    };
    test-key-edit-refused-catchably = {
      expr = refused (r (entries.igloo // { addr = "evil"; }));
      expected = true;
    };
    # The hint locates and never decides: renaming a member to another's name is refused.
    test-hint-is-not-a-verdict = {
      expr = refused (r (entries.igloo // { name = "renamed"; }));
      expected = true;
    };
    test-forged-name-refused-catchably = {
      expr = refused (r {
        name = "igloo";
        addr = "10.9.9.9";
        id_hash = "host:1";
      });
      expected = true;
    };
    test-hintless-declaration-refused-catchably = {
      expr = refused (r {
        addr = "10.0.0.1";
      });
      expected = true;
    };
    test-cyclic-registry-evaluates = {
      expr = cyclic;
      expected = "10.0.0.2-c";
    };
    # A custom locator field.
    test-hint-field-is-the-callers = {
      expr = identifierOf { hint = "label"; } {
        entries.a = {
          label = "a";
        };
        isCanonical = v: k: v.label == k;
      } "gen-probe.door" { label = "a"; };
      expected = "a";
    };
    # C2: two entries under one hint that both pass the verdict (a federation-shaped registry, one
    # map holding a minted node filed under two identifiers) is ambiguity, not a silent first-pick.
    test-ambiguous-declaration-refused-catchably = {
      expr = refused ambiguous;
      expected = true;
    };
    # C3: identifierOf's own registry record is a published door and is CLOSED (R5) — an unknown field
    # (the spec's own former field name, `hintOf`) is refused by name, not aborted uncatchably.
    test-unknown-identifierOf-option-refused-catchably = {
      expr = refused (
        identifierOf { } {
          inherit entries;
          isCanonical = isCanonical entries;
          hintOf = "x";
        } "gen-probe.door" "igloo"
      );
      expected = true;
    };
  };

  # Every refusal names the door first and the construct last (R6).
  flake.testsError.door-refusals =
    let
      pin = msg: {
        type = "ThrownError";
        msg = "^gen-probe[.]door: ${msg}$";
      };
    in
    {
      test-unknown-option-names-field-and-accepted-set = {
        expr = checkOptions "gen-probe.door" [ "a" "b" ] {
          a = 1;
          colr = 1;
        };
        expectedError = pin "'colr' is not an option of this door; the options are closed [(]accepted: 'a', 'b'[)] [(]in prelude[.]checkOptions[)]";
      };
      test-non-set-options-named = {
        expr = checkOptions "gen-probe.door" [ "a" ] 3;
        expectedError = pin "the options must be an attrset, not a int [(]accepted: 'a'[)] [(]in prelude[.]checkOptions[)]";
      };
      test-missing-field-named = {
        expr = checkRequired "gen-probe.door" [ "a" "b" ] { a = 1; };
        expectedError = pin "required field 'b' is missing [(]required: 'a', 'b'[)] [(]in prelude[.]checkRequired[)]";
      };
      test-non-set-record-named = {
        expr = checkRequired "gen-probe.door" [ "a" ] null;
        expectedError = pin "the argument must be an attrset, not a null [(]required: 'a'[)] [(]in prelude[.]checkRequired[)]";
      };
      test-unknown-identifier-named = {
        expr = r "nope";
        expectedError = pin "reference 'nope' names no entry of the registry [(]in prelude[.]identifierOf[)]";
      };
      test-wrong-form-named = {
        expr = r 1;
        expectedError = pin "expected an identifier [(]a string[)] or a declaration [(]an attrset[)], got a int [(]in prelude[.]identifierOf[)]";
      };
      test-hintless-declaration-named = {
        expr = r { addr = "10.0.0.1"; };
        expectedError = pin "a declaration must carry a string 'name' to locate it [(]expected an attrset[)] [(]in prelude[.]identifierOf[)]";
      };
      test-non-member-named = {
        expr = r (entries.igloo // { addr = "evil"; });
        expectedError = pin "declaration 'igloo' is not a member of the registry [(]available: 'igloo', 'yurt'[)] [(]in prelude[.]identifierOf[)]";
      };
      test-renamed-non-member-named = {
        expr = r (entries.yurt // { addr = "evil"; });
        expectedError = pin "declaration 'renamed' is not a member of the registry [(]available: 'igloo', 'yurt'[)] [(]in prelude[.]identifierOf[)]";
      };
      # C2: named and catchable, listing every candidate it passed as (not the first, silently).
      test-ambiguous-declaration-named = {
        expr = ambiguous;
        expectedError = pin "declaration 'twin' is ambiguous: it matches more than one entry of the registry [(]candidates: 'twinA', 'twinB'[)] [(]in prelude[.]identifierOf[)]";
      };
      # C3: this refusal fires before any door is known (it is identifierOf's OWN registry record, bound
      # first per R6's stated order), so it names the construct itself rather than the caller's door
      # — the one place `prelude.identifierOf` cannot yet name the published door the caller invoked.
      test-unknown-identifierOf-option-named = {
        expr = identifierOf { } {
          inherit entries;
          isCanonical = isCanonical entries;
          hintOf = "x";
        } "gen-probe.door" "igloo";
        expectedError = {
          type = "ThrownError";
          msg = "^gen-prelude[.]identifierOf: 'hintOf' is not an option of this door; the options are closed [(]accepted: 'entries', 'isCanonical'[)] [(]in prelude[.]checkOptions[)]$";
        };
      };
      # P2 (R7): the options step comes first, so the pre-P2 call shape — the registry where the
      # options go — is refused by name at the options door, never silently read as options.
      test-pre-p2-call-shape-named = {
        expr = identifierOf {
          inherit entries;
          isCanonical = isCanonical entries;
        } "gen-probe.door" "igloo";
        expectedError = {
          type = "ThrownError";
          msg = "^gen-prelude[.]identifierOf: 'entries' is not an option of this door; the options are closed [(]accepted: 'hint', 'form'[)] [(]in prelude[.]checkOptions[)]$";
        };
      };
      # The hint and form moved to the options step: in the registry they are unknown fields.
      test-hint-in-the-registry-named = {
        expr = identifierOf { } {
          inherit entries;
          isCanonical = isCanonical entries;
          hint = "name";
        } "gen-probe.door" "igloo";
        expectedError = {
          type = "ThrownError";
          msg = "^gen-prelude[.]identifierOf: 'hint' is not an option of this door; the options are closed [(]accepted: 'entries', 'isCanonical'[)] [(]in prelude[.]checkOptions[)]$";
        };
      };
    };

  # ONE SOURCE: each checker throws EXACTLY `refusals.<name>` of its own arguments,
  # the published text downstream cells compose their expectations through. The pair with
  # `door-refusals` above is the oracle: a checker that stops throwing its renderer reds a cell
  # here, and a renderer whose wording moves reds the literal pin there.
  flake.testsError.refusal-texts =
    let
      exactly = m: {
        type = "ThrownError";
        msg = "^" + genPrelude.escapeRegex m + "$";
      };
      d = "gen-probe.door";
    in
    {
      test-unknownOption = {
        expr = checkOptions d [ "a" "b" ] {
          a = 1;
          colr = 1;
        };
        expectedError = exactly (refusals.unknownOption d [ "a" "b" ] "colr");
      };
      test-optionsNotASet = {
        expr = checkOptions d [ "a" ] 3;
        expectedError = exactly (refusals.optionsNotASet d [ "a" ] 3);
      };
      test-missingField = {
        expr = checkRequired d [ "a" "b" ] { a = 1; };
        expectedError = exactly (refusals.missingField d [ "a" "b" ] "b");
      };
      test-recordNotASet = {
        expr = checkRequired d [ "a" ] null;
        expectedError = exactly (refusals.recordNotASet d [ "a" ] null);
      };
      test-guardedField = {
        expr = checkGuarded d "gen-probe.options" [ "maxDepth" ] { maxDepth = 1; };
        expectedError = exactly (refusals.guardedField d "gen-probe.options" "maxDepth");
      };
      test-unknownReference = {
        expr = r "nope";
        expectedError = exactly (refusals.unknownReference d "nope");
      };
      test-notAReference = {
        expr = r 1;
        expectedError = exactly (refusals.notAReference d "an attrset" 1);
      };
      test-unlocatedDeclaration = {
        expr = r { addr = "10.0.0.1"; };
        expectedError = exactly (refusals.unlocatedDeclaration d "name" "an attrset");
      };
      test-unregisteredDeclaration = {
        expr = r (entries.igloo // { addr = "evil"; });
        expectedError = exactly (
          refusals.unregisteredDeclaration d "igloo" [
            "igloo"
            "yurt"
          ]
        );
      };
      test-ambiguousDeclaration = {
        expr = ambiguous;
        expectedError = exactly (
          refusals.ambiguousDeclaration d "twin" [
            "twinA"
            "twinB"
          ]
        );
      };
    };
}
