## Summary

<!-- What does this change do, and why? -->

## Related issue

<!-- Closes #... , if applicable -->

## Checklist

- [ ] Branch named `feat/*` or `fix/*`, so the version bump and the release are automated (see `docs/CONTRIBUTING.md`)
- [ ] `mvn verify` passes locally (unit + integration tests)
- [ ] New/changed behavior is covered by a scenario in `src/test/java/.../sendverifyemail/*Scenario.java`, wired into `SendVerifyEmailStepIT.java`
- [ ] Documentation updated in both languages (`README.md` **and** `README.fr.md`, `docs/` **and** `docs/fr/`) if config parameters, variables, defaults or behavior changed
- [ ] `CHANGELOG.md` updated under `[Unreleased]` for any user-visible change
