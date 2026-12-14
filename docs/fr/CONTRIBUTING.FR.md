# Contribuer

[English](../CONTRIBUTING.md) | **Français**

Merci de l'intérêt que vous portez à ce projet. Ce document décrit l'installation locale, la structure des tests, les conventions de code, la gestion des versions et le déroulement des pull requests.

## Prérequis

- Java 17 (JDK)
- Maven 3.9 ou supérieur

Docker n'est pas nécessaire pour développer en local. Les tests d'intégration utilisent par défaut le mode `distribution` de Keycloak, qui télécharge et décompresse une vraie version de Keycloak pour l'exécuter comme un simple processus externe — aucun conteneur n'entre en jeu, et aucun n'est utilisé en CI non plus (voir « Ajouter le support d'une nouvelle version Keycloak » plus bas).

## Organisation du projet

- `src/main/java` — le provider du step de workflow et sa factory (`SendVerifyEmailStepProvider`, `SendVerifyEmailStepProviderFactory`)
- `src/main/resources/META-INF/services` — fichier d'enregistrement SPI découvert par Keycloak au démarrage
- `src/test/java` — les tests unitaires (métadonnées du step) et les tests d'intégration (`*IT.java`), basés sur le test-framework officiel de Keycloak
- `scripts/build-tests.sh` — construit et teste le provider. Sans argument ou avec une version, compile et teste les sources contre elle ; avec `all`, construit un seul JAR et teste ce même fichier sur toutes les versions supportées ; `--jar <fichier>` teste un JAR existant. Accepte aussi une version qui n'est pas encore listée dans `kc-versions.sh` (avec un avertissement) : c'est ainsi que `new-keycloak-version.yml` teste les versions candidates.
- `scripts/kc-versions.sh` — source de vérité unique pour la plage de versions Keycloak supportées
- `scripts/compute-next-version.sh` — calcule le prochain numéro de version sémantique de l'extension à partir de la dernière release publiée et d'un bump `minor`/`patch` ; utilisé par `ci.yml` sur les branches `feat/*`/`fix/*`/`kc-fix/*` (voir « Gestion des versions et releases » plus bas)
- `scripts/render-readme-compat-table.sh` — régénère le tableau de compatibilité dans `README.md`/`README.fr.md` à partir de `scripts/kc-versions.sh`
- `scripts/date-changelog.sh` — déplace les entrées `[Unreleased]` de `CHANGELOG.md` dans une section datée pour la prochaine version ; utilisé par `ci.yml` sur les branches ayant une pull request prête
- `scripts/check-pom-kc-versions-sync.sh` — échoue si la version de build de `pom.xml` diverge de la version maximale supportée dans `scripts/kc-versions.sh`
- `docs/` — documentation de contribution et de sécurité (en anglais dans `docs/`, en français dans `docs/fr/`)
- `docs/examples/` — définitions de workflow prêtes à poster, référencées depuis le README
- `.github/workflows/` — CI, release, CodeQL, `pr-ready.yml` (lance la CI pour dater le changelog quand une pull request devient prête) et `new-keycloak-version.yml` (détection planifiée des nouvelles versions Keycloak)

## Build et tests

L'extension est livrée sous la forme d'un JAR unique avec son propre numéro de version sémantique (voir `scripts/kc-versions.sh` pour les versions Keycloak supportées, qui ne sont jamais encodées dans la version de l'artefact lui-même). Sur `main`, `pom.xml` compile toujours contre la version Keycloak supportée la plus récente.

Pour construire et valider intégralement l'extension sur une version Keycloak précise (tests unitaires et d'intégration) :

```bash
bash scripts/build-tests.sh 26.7
```

Sans argument, la commande valide contre la version déjà déclarée dans `pom.xml` (c'est-à-dire la version de build courante) :

```bash
bash scripts/build-tests.sh
```

L'extension est livrée sous la forme d'un JAR unique : c'est ce fichier qui doit fonctionner partout. Passez `all` pour le construire une fois et le tester sur toutes les versions Keycloak listées dans `scripts/kc-versions.sh`, avec arrêt au premier échec :

```bash
bash scripts/build-tests.sh all
```

Pour tester un JAR déjà construit, par exemple celui d'une release, lancez dessus les tests des sources correspondantes :

```bash
bash scripts/build-tests.sh --jar chemin/vers/extension.jar 26.8
```

Chaque exécution couvre les tests unitaires et d'intégration (`mvn verify`) et démarre un vrai serveur Keycloak grâce au [test-framework officiel de Keycloak](https://github.com/keycloak/keycloak/tree/main/test-framework) (API Admin, realms/utilisateurs/workflows, faux serveur SMTP pour capturer les emails). Le mode du serveur est piloté par la variable d'environnement `KC_TEST_SERVER` ; par défaut, il vaut `distribution` (une vraie version de Keycloak décompressée et lancée comme processus externe — voir « Prérequis » ci-dessus). Il est aussi possible d'invoquer Maven directement et de choisir le mode `embedded`, qui démarre Keycloak dans la même JVM que les tests — pratique pour déboguer localement (voir « VS Code » ci-dessous) :

```bash
KC_TEST_SERVER=embedded mvn verify
```

Avant d'ouvrir une pull request, vérifiez que `mvn verify` passe en local. La CI exécute ensuite `scripts/build-tests.sh all` à chaque push : un changement doit donc passer sur toutes les versions Keycloak supportées, pas seulement sur la plus récente.

La propriété `revision` de `pom.xml` doit rester une valeur littérale (pas de placeholder `${...}`) : le résolveur Maven propre au test-framework l'exige. Le workflow de release contourne cette contrainte en passant explicitement `-Dproject-version=...`/`-Drevision=...`.

### Structure des tests

Tous les scénarios du step `send-verify-email` se trouvent sous `src/test/java/.../sendverifyemail/` :

- `SendVerifyEmailStep*Scenario.java` — une classe `abstract` par scénario (mode par défaut, message personnalisé, client/redirect URI, reset-email-verification, actions du lien, éligibilité de l'utilisateur, planification), qui porte les méthodes `@Test` et leurs assertions.
- `SendVerifyEmailStepIT.java` — la seule classe réellement exécutée par Maven ou un IDE. Elle enveloppe chaque scénario dans une sous-classe `@Nested @KeycloakIntegrationTest`, où chaque méthode `@Test` est redéclarée en une ligne, via un `@Override` qui appelle `super.xxx()`.

Pour ajouter un nouveau scénario, suivez ce modèle : créez un fichier `*Scenario.java`, puis reliez-le à `SendVerifyEmailStepIT.java`. Deux règles comptent et sont faciles à oublier :
- La redéclaration `@Override` — et non un corps `@Nested` vide — est indispensable pour que le panneau Testing de VS Code détecte le test : il ne résout pas les méthodes `@Test` héritées d'un autre fichier, alors même que Maven les exécute très bien dans les deux cas.
- C'est aussi cette structure qui permet à l'exécution du fichier `SendVerifyEmailStepIT.java` dans son ensemble de démarrer un **unique** serveur Keycloak partagé par tous les scénarios (`LifeCycle.GLOBAL` nécessite une seule JVM, et le Test Runner de VS Code lance une JVM par classe de premier niveau), plutôt qu'un serveur par scénario.

### VS Code

Le fichier `.vscode/settings.json`, versionné, fournit deux profils `java.test.config` pour le panneau Testing : `tests-fast` (mode `distribution`) et `tests-with-debug` (mode `embedded`, pour déboguer pas à pas le code du provider). Trois pièges à connaître :

- **Processus Keycloak orphelin** : si un run `tests-fast` est interrompu en cours de route (bouton Stop, déconnexion du débogueur), le processus Keycloak externe peut rester actif et continuer à occuper le port 8080. Pour y remédier : `lsof -nP -iTCP:8080 -sTCP:LISTEN`, puis `kill <pid>`.
- **`KC_TEST_SERVER_REUSE` est cassé sur macOS** : ne l'utilisez pas. Le `fuser` intégré à macOS ne prend pas en charge la syntaxe `-n tcp` dont le test-framework a besoin pour déterminer si un serveur peut être réutilisé.
- **`tests-with-debug` (mode embedded) échoue avec `ERROR: The ForkJoinPool has been initialized with the wrong thread factory`** : cette erreur peut devenir reproductible (et non plus seulement occasionnelle) après plusieurs renommages ou rechargements de fichiers au sein d'une même session VS Code, même sans aucune modification de `pom.xml` ni de `.vscode/settings.json`. La cause n'est ni un dossier de sortie `bin/` obsolète, ni un mauvais JDK — deux pistes à écarter en premier car rapides à vérifier (`rm -rf bin/`, et le panneau Java Projects → projet → Classpath → JDK Runtime doit afficher `JavaSE-17`). Si ces deux vérifications sont concluantes et que l'erreur persiste, lancez **« Java: Clean Workspace Cache »** depuis la palette de commandes, puis rechargez la fenêtre : cette opération purge l'état obsolète conservé par le Java Language Server, ce qui constitue la véritable correction dans ce cas.

## Conventions de code

- Le code reste en anglais, y compris les commentaires, les messages de log et les messages de commit.
- Privilégiez des changements petits et ciblés. Évitez les abstractions spéculatives ou les options de configuration qui ne sont pas nécessaires au changement en cours.
- N'ajoutez un commentaire que lorsque le *pourquoi* n'est pas évident à la lecture du code (contournement, contrainte non évidente, invariant subtil). Ne reformulez pas ce que le code dit déjà.
- Tout nouveau comportement doit être couvert par un nouveau scénario (voir « Structure des tests » ci-dessus), en respectant la structure de test existante (voir `support/AbstractSendVerifyEmailWorkflowTest.java`).
- Alignez autant que possible les paramètres de configuration du step et leurs valeurs par défaut sur l'API Admin native (`UserResource.verifySendEmailParams`), comme documenté dans le README.

## Documentation

La documentation est bilingue : chaque page possède un équivalent qui doit être mis à jour dans la même pull request.

| Anglais | Français |
| --- | --- |
| `README.md` | `README.fr.md` |
| `docs/CONTRIBUTING.md` | `docs/fr/CONTRIBUTING.FR.md` |
| `docs/SECURITY.md` | `docs/fr/SECURITY.FR.md` |
| `docs/examples/*.yml` | `docs/examples/*.fr.yml` |

`CHANGELOG.md` reste uniquement en anglais. Deux règles supplémentaires s'appliquent :

- Le tableau de compatibilité des deux READMEs est encadré par les marqueurs `<!-- kc-compat:start -->` / `<!-- kc-compat:end -->` et généré automatiquement : modifiez `scripts/kc-versions.sh` puis lancez `bash scripts/render-readme-compat-table.sh`, plutôt que d'éditer le tableau à la main.
- Tout changement des paramètres de configuration du step, des variables de template, des valeurs par défaut ou du comportement doit être répercuté dans les deux READMEs ainsi que dans `CHANGELOG.md`, sous `[Unreleased]`.

## Gestion des versions et releases

Les releases sont déclenchées par la fusion d'une pull request depuis une branche portant l'un de ces préfixes — il n'y a pas d'étape de release manuelle séparée pour un changement normal :

| Préfixe de branche | Incrément | À utiliser pour |
| --- | --- | --- |
| `feat/*` | mineur (`X.Y.0`) | Une nouvelle fonctionnalité |
| `fix/*` | patch (`X.Y.Z`) | Un correctif de bug |
| `kc-fix/*` | patch (`X.Y.Z`) | La correction d'une incompatibilité Keycloak (voir « Ajouter le support d'une nouvelle version Keycloak » plus bas) |

À chaque push sur une telle branche, `ci.yml` calcule la prochaine version à partir de la dernière release publiée (`scripts/compute-next-version.sh`) et la committe dans `pom.xml` (`project-version`/`revision`) — inutile d'incrémenter la version vous-même. Si la pull request n'est pas un brouillon, `ci.yml` date aussi le changelog (`scripts/date-changelog.sh`) et ne le pousse que si les tests passent ; `pr-ready.yml` lance ce run à l'ouverture d'une pull request ou à sa sortie du brouillon. Ainsi, continuez d'écrire sous `[Unreleased]`, les push suivants fusionnent les nouvelles entrées dans la section de cette version. Chacun de ces runs remet aussi la date du jour (UTC) sur la section : c'est la date du dernier run, pas celle de la publication. Pour une pull request venant d'un fork, cela se fait à votre premier push après qu'elle est prête. La fusion de la PR déclenche ensuite `release.yml`, qui construit, tague et publie la release automatiquement, avec la version déjà committée par `ci.yml`. Les notes de release commencent par la section de cette version dans `CHANGELOG.md`, suivie des notes générées par GitHub.

Une branche `kc-support/*` (ouverte automatiquement par `new-keycloak-version.yml`, voir plus bas) fonctionne différemment : elle n'incrémente pas la version de l'extension et ne déclenche pas de release, puisqu'aucun code n'a changé — le JAR de la dernière release déjà publiée a été testé sur les nouvelles versions, et la fusionner ne fait qu'étendre la plage de compatibilité documentée sur les notes de cette release.

### Si vous contribuez depuis un fork

`ci.yml` se déclenche sur `push`, dans le dépôt qui porte la branche : une branche poussée sur un fork est compilée, testée et versionnée par les Actions du fork, pas par ce dépôt. Activez Actions sur votre fork si ce n'est pas déjà fait (**Settings → Actions**, ou via la bannière proposée à la première ouverture de l'onglet Actions). Chaque push sur votre branche `feat/*` ou `fix/*` y déclenche alors `ci.yml`, qui committe l'incrément de version sur votre branche et exécute la suite de tests complète. Récupérez ce commit avant de pousser à nouveau ; seul `ci.yml` a besoin de s'exécuter sur votre fork, les autres workflows du dépôt ne le concernent pas.

## Ajouter le support d'une nouvelle version Keycloak

Le tableau `SUPPORTED_KC_VERSIONS` de `scripts/kc-versions.sh` est la source de vérité unique pour la compatibilité Keycloak de l'extension. Il contient une entrée par version mineure supportée, sous forme de version complète : le dernier patch de cette mineure ayant réussi les tests (un patch peut casser quelque chose, donc chacun est testé). Les mineures doivent rester contiguës (sans trou), et la dernière entrée doit être égale à `keycloak.version` dans `pom.xml` — invariant vérifié en CI par `scripts/check-pom-kc-versions-sync.sh`. Les READMEs affichent la plage des mineures.

Pour étendre la plage à une mineure plus récente, ou faire passer une mineure à un patch plus récent :

1. Ajouter la version complète à `SUPPORTED_KC_VERSIONS` dans `scripts/kc-versions.sh` (par exemple `26.9.0`), à la place de l'entrée de la même mineure s'il y en a une.
2. Reporter la dernière entrée de cette liste dans `keycloak.version` de `pom.xml`.
3. Lancer `bash scripts/build-tests.sh all` pour valider toutes les versions désormais listées dans `scripts/kc-versions.sh`, y compris la nouvelle, et corriger les éventuelles incompatibilités d'API.
4. Lancer `bash scripts/render-readme-compat-table.sh` pour rafraîchir le tableau de compatibilité dans `README.md`/`README.fr.md`.

Si une version listée devient incompatible et qu'aucun correctif ne permet de la faire fonctionner sur toute la plage, retirez-la de `scripts/kc-versions.sh` plutôt que de livrer une version cassée. Retirer une version autre que la plus basse impose de retirer également tout ce qui se trouve en dessous, afin que la liste reste sans trou. Les utilisateurs d'une version retirée doivent alors rester sur une version antérieure de l'extension, ou mettre à jour Keycloak.

Les nouvelles versions de Keycloak sont normalement détectées automatiquement par `.github/workflows/new-keycloak-version.yml` (planifié chaque jour, ou déclenchable manuellement via `workflow_dispatch`, en forçant éventuellement `keycloak_version` à une mineure ou à une version complète). Les candidates sont le dernier patch de chaque mineure supportée s'il est plus récent que celui testé, et le dernier patch de chaque mineure plus récente. Il exécute la suite de tests d'intégration réels sur chaque candidate — pas un simple test de fumée — deux fois : sur le JAR de la dernière release, avec les tests de son tag, puis sur les sources de `main`. Les tests continuent après un échec et leurs résultats par version figurent dans le résumé du run. Il ouvre une seule pull request pour tout le lot plutôt que de pousser directement sur `main` :

- **Tous les tests réussissent** — ouverture d'une PR depuis une branche `kc-support/<candidates>` qui inscrit les candidates dans `scripts/kc-versions.sh`, reporte sa dernière entrée dans `pom.xml` et rafraîchit les deux READMEs ; aucune modification de code. La fusionner ne fait que mettre à jour la plage de compatibilité sur les notes de la dernière release déjà publiée — pas de reconstruction, pas de nouvelle release, puisque le JAR publié a réussi les tests sur ces versions.
- **Au moins un test échoue** — ouverture d'une PR en brouillon (*draft*) depuis une branche `kc-fix/<candidates>`, avec la même mise à jour de la liste de versions, plus une issue de suivi listant toutes les versions en échec que la PR referme à la fusion. Le check de cette branche reste rouge tant que la CI n'y a pas réussi : corrigez les incompatibilités (contournement par réflexion runtime si seule une signature a changé, ou réduction de la plage supportée en la gardant contiguë — voir « Si une version listée devient incompatible » ci-dessus) ou, si seul le JAR publié a échoué, lancez simplement la CI sur la branche pour préparer une nouvelle release. Comme fusionner cette PR correspond à un vrai changement de code, elle est versionnée et publiée exactement comme une branche `fix/*` (voir « Gestion des versions et releases » ci-dessus) — aucun calcul de version spécifique.

Le chemin « tests réussis » a déjà été exercé en conditions réelles (Keycloak 26.8 a été ajouté ainsi). Le chemin d'échec (branche `kc-fix/*` et issue de suivi) n'a pas encore tourné face à une version réellement incompatible : relisez attentivement son résultat la première fois.

## Pull requests

1. Forker le dépôt et créer une branche depuis `main`, nommée `feat/<courte-description>` ou `fix/<courte-description>` selon le type de changement (voir « Gestion des versions et releases » ci-dessus).
2. Effectuer la modification, avec des tests couvrant le nouveau comportement.
3. Vérifier que `mvn verify` passe (tests unitaires et d'intégration) et que la CI est verte sur votre branche.
4. Mettre à jour la documentation dans les deux langues ainsi que `CHANGELOG.md` si le changement est visible pour l'utilisateur (voir « Documentation » ci-dessus).
5. Ouvrir une pull request décrivant le changement et sa motivation, en liant toute issue associée.
6. Rester réactif aux retours de revue : des commits de suivi petits et incrémentaux sont préférés aux réécritures avec force-push en cours de revue.

## Signaler des bugs et demander des fonctionnalités

Utilisez les templates d'issue GitHub. Recherchez d'abord dans les issues existantes pour éviter les doublons.

## Failles de sécurité

N'ouvrez pas d'issue publique pour signaler une faille de sécurité. Voir [SECURITY.FR.md](SECURITY.FR.md).
