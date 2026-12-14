# Step de workflow Keycloak : `send-verify-email`

[![CI](https://github.com/jul-m/keycloak-workflow-send-verify-email/actions/workflows/ci.yml/badge.svg)](https://github.com/jul-m/keycloak-workflow-send-verify-email/actions/workflows/ci.yml)
[![CodeQL](https://github.com/jul-m/keycloak-workflow-send-verify-email/actions/workflows/codeql.yml/badge.svg)](https://github.com/jul-m/keycloak-workflow-send-verify-email/actions/workflows/codeql.yml)
[![Dernière release](https://img.shields.io/github/v/release/jul-m/keycloak-workflow-send-verify-email?label=release)](https://github.com/jul-m/keycloak-workflow-send-verify-email/releases/latest)
[![Licence](https://img.shields.io/badge/licence-Apache--2.0-blue.svg)](LICENSE)

[English](README.md) | **Français**

Extension Keycloak qui ajoute un step `send-verify-email` aux
[workflows Keycloak](https://www.keycloak.org/docs/latest/server_admin/#_workflows). Le step envoie
à l'utilisateur un lien d'action signé, le même que celui produit par l'endpoint `send-verify-email`
de l'API Admin native, sans script ni planificateur externe.

```yaml
name: Verify email on user creation
on: user-created
steps:
  - uses: send-verify-email
```

## Sommaire

- [Pourquoi ce step](#pourquoi-ce-step)
- [Prérequis](#prérequis)
- [Installation](#installation)
- [Compatibilité](#compatibilité)
- [Démarrage rapide](#démarrage-rapide)
- [Référence de configuration](#référence-de-configuration)
- [Modes d'envoi](#modes-denvoi)
- [Variables de template](#variables-de-template)
- [Exemples](#exemples)
- [Comportement et limites](#comportement-et-limites)
- [Dépannage](#dépannage)
- [Contribuer](#contribuer)
- [Sécurité](#sécurité)
- [Licence](#licence)

## Pourquoi ce step

Les workflows Keycloak n'ont longtemps permis d'envoyer qu'une simple notification
(`notify-user`), et non un lien *actionnable* qui laisse l'utilisateur vérifier son adresse email,
définir un mot de passe et accomplir les required actions de son compte. Pour en obtenir un, il
fallait appeler l'API Admin depuis un script externe.

- **Sous Keycloak 26.7**, aucun step natif n'envoie un tel lien : cette extension est le seul moyen
  de le faire depuis un workflow.
- **Keycloak 26.8** a ajouté un step natif `invite-user`, qui envoie un lien execute-actions avec
  l'email standard du thème. `send-verify-email` couvre aussi ce cas, et va plus loin.

| Capacité | `invite-user` (Keycloak 26.8+) | `send-verify-email` |
| --- | --- | --- |
| Disponible sous Keycloak 26.7 | Non | Oui |
| Lien embarquant des required actions (execute-actions) | Oui (`actions`, par défaut `UPDATE_PASSWORD` et `VERIFY_EMAIL`) | Oui (`link_actions`) |
| Simple lien verify-email, identique à celui de l'endpoint `send-verify-email` de l'API Admin | Non | Oui (par défaut) |
| Message et sujet personnalisés, avec variables utilisateur et realm | Non (toujours l'email execute-actions du thème) | Oui (`message`, `subject`) |
| Durée de vie du lien configurable | Non (toujours la valeur par défaut du realm) | Oui (`lifespan`) |
| Variables dans l'URI de redirection | Non | Oui |
| Réinitialisation de `emailVerified` avant l'envoi, pour forcer une nouvelle confirmation | Non | Oui (`reset_email_verification`) |

Concrètement, cela rend possibles les scénarios suivants sans automatisation externe :

- **Onboarding** : à la création d'un compte (`user-created`, ou à l'ajout dans un groupe), envoyer
  un lien avec votre propre texte, votre durée de validité et votre page d'arrivée.
- **Relances** : renvoyer périodiquement un simple lien de vérification aux utilisateurs qui n'ont
  jamais confirmé leur adresse, sans leur imposer d'autre action.
- **Re-vérification** : réinitialiser `emailVerified` et redemander une confirmation d'adresse
  après un changement de politique ou de fournisseur de messagerie.

Si vous utilisez Keycloak 26.8 ou supérieur et n'avez besoin que d'une invitation standard avec
l'email du thème, le step natif `invite-user` suffit, sans extension. Ce step valide également le
client, l'URI de redirection et la configuration du hostname dès la création du workflow, et accepte
une option `--hostname` en URL complète à la place de la `frontendUrl` du realm (voir
[Comportement et limites](#comportement-et-limites)).

La validation de l'utilisateur, du client et de l'URI de redirection, ainsi que toutes les valeurs
par défaut, sont déléguées au même code interne que l'API Admin native
(`UserResource.verifySendEmailParams`), afin de rester cohérent avec le reste de Keycloak.

## Prérequis

| Prérequis | Détails |
| --- | --- |
| Keycloak | Une version listée dans le [tableau de compatibilité](#compatibilité). |
| Fonctionnalité `workflows` | Fonctionnalité Keycloak supportée, activée par défaut. Aucun `--features=workflows` à passer, sauf si un administrateur l'a explicitement désactivée. |
| SMTP du realm | Une configuration **Realm settings → Email** fonctionnelle. Le step envoie ses emails via le fournisseur d'email de Keycloak. |
| URL publique de base | **Obligatoire.** Configurez la `frontendUrl` du realm ou `--hostname` de Keycloak sous forme d'URL complète. La création du workflow est rejetée si aucune des deux n'est configurée (voir [Comportement et limites](#comportement-et-limites)). |

## Installation

1. Télécharger le JAR depuis la page
   [Releases](https://github.com/jul-m/keycloak-workflow-send-verify-email/releases). Chaque release
   fournit un **JAR unique** couvrant toutes les versions Keycloak listées dans ses notes de
   version ; le numéro de version de l'extension n'encode jamais une version de Keycloak.
2. Facultatif : vérifier le téléchargement par rapport au digest SHA-256 que GitHub publie pour
   l'asset (visible sur la page de release, ou via `gh release view`) :

   ```bash
   version=<version> # ex. 0.1.0
   jar="keycloak-workflow-send-verify-email-$version.jar"
   gh release view "v$version" --repo jul-m/keycloak-workflow-send-verify-email \
     --json assets --jq ".assets[] | select(.name == \"$jar\") | .digest"
   sha256sum "$jar"
   ```

   Les deux commandes doivent afficher le même digest.
3. Copier le JAR dans le répertoire `providers/` de Keycloak.
4. Reconstruire le serveur puis redémarrer Keycloak :

   ```bash
   bin/kc.sh build
   bin/kc.sh start
   ```

Pour confirmer que le step est bien enregistré, vérifier que `send-verify-email` figure dans la
catégorie de providers `workflow-step` :

- **Console d'administration** : passer sur le realm **master**, ouvrir **Server info**, puis
  l'onglet **Provider info**.
- **API REST** :

  ```bash
  curl -s -H "Authorization: Bearer $TOKEN" \
    "https://keycloak.example.com/admin/serverinfo" \
    | jq '.providers."workflow-step".providers | keys'
  ```

## Compatibilité

<!-- kc-compat:start -->
| Keycloak | Extension |
| --- | --- |
| 26.7.x - 26.8.x | Dernière release (voir les [Releases](https://github.com/jul-m/keycloak-workflow-send-verify-email/releases) pour les versions antérieures de l'extension et leur plage de compatibilité) |
<!-- kc-compat:end -->

Ce tableau est généré à partir de [`scripts/kc-versions.sh`](scripts/kc-versions.sh), source de
vérité unique de la plage supportée :

- Le JAR publié lui-même est testé sur un vrai serveur Keycloak de chaque version listée avant
  chaque release, et chaque release GitHub indique la plage sur laquelle elle a été validée.
- Les nouvelles versions de Keycloak, patchs compris, sont détectées automatiquement, soumises aux
  mêmes tests d'intégration (voir [`new-keycloak-version.yml`](.github/workflows/new-keycloak-version.yml)),
  puis enregistrées via une pull request revue.

## Démarrage rapide

Dans la console d'administration, ouvrez la page **Workflows** de votre realm et créez un workflow.
L'éditeur attend la définition complète sous forme de YAML : les paramètres d'un step s'écrivent
sous `with:`, et non dans un formulaire. Collez la définition suivante pour envoyer un lien de
vérification à chaque nouvel utilisateur, avec le template verify-email standard de Keycloak :

```yaml
name: Verify email on user creation
on: user-created
steps:
  - uses: send-verify-email
```

Créez ensuite un utilisateur doté d'une adresse email dans ce realm : il reçoit l'email de
vérification.

Pour du scripting ou de l'automatisation, postez la même définition sur l'API Admin REST, qui
accepte aussi bien le YAML que le JSON. Enregistrez-la dans `workflow.yml` puis exécutez :

```bash
curl -X POST "https://keycloak.example.com/admin/realms/myrealm/workflows" \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/yaml" \
  --data-binary @workflow.yml
```

`$TOKEN` est un token d'accès administrateur pour le realm cible. Utilisez
`Content-Type: application/json` pour poster l'équivalent JSON.

## Référence de configuration

Le step s'applique aux ressources de type **utilisateur**. Tous les paramètres sont optionnels :

| Paramètre | Type | Défaut | Description |
| --- | --- | --- | --- |
| `message` | chaîne | *(aucun)* | Corps d'email personnalisé. Le renseigner bascule le step en [mode message personnalisé](#modes-denvoi). Accepte les [variables de template](#variables-de-template). |
| `subject` | chaîne | `accountNotificationSubject` | Sujet utilisé en mode message personnalisé. Normalement une clé de message Keycloak ; accepte les [variables de template](#variables-de-template). |
| `client_id` | chaîne | Le client système utilisé par l'API Admin native | Client servant à valider `redirect_uri` et inscrit dans le token d'action. |
| `redirect_uri` | chaîne | *(aucun)* | Destination de l'utilisateur une fois le lien traité. Une valeur statique est validée contre le client `client_id` à la création du workflow ; une valeur avec variables est validée après substitution à l'exécution. Accepte les [variables de template](#variables-de-template). |
| `lifespan` | entier (secondes) | La durée `action-token-generated-by-admin` du realm | Durée de validité du token d'action généré. |
| `reset_email_verification` | booléen | `false` | Si `true`, remet `emailVerified` à `false` et ajoute la required action native `VERIFY_EMAIL` avant l'envoi. |
| `link_actions` | liste de chaînes | *(aucun)* | Required actions (par exemple `UPDATE_PASSWORD`, `VERIFY_EMAIL`) embarquées dans le lien : l'utilisateur doit les accomplir lorsqu'il le suit. Le renseigner transforme le lien en [lien execute-actions](#modes-denvoi), indépendamment de `reset_email_verification`. Si vous combinez les deux, ajoutez `VERIFY_EMAIL` à la liste : sinon l'adresse reste non vérifiée et l'utilisateur doit la confirmer via un second email. Même sémantique que le paramètre `actions` du step natif `invite-user` (Keycloak 26.8+). Les noms d'action inconnus sont rejetés à la création du workflow. |

## Modes d'envoi

Deux paramètres déterminent l'email envoyé. `link_actions` sélectionne le **type de lien**, et
`message` le **template** utilisé pour le rendu :

| `message` | `link_actions` | Lien | Template d'email |
| --- | --- | --- | --- |
| *(absent)* | *(absent)* | Verify-email | Template verify-email du thème |
| *(absent)* | renseigné | Execute-actions | Template execute-actions du thème |
| renseigné | *(absent)* | Verify-email | Template de notification de workflow, avec votre message en corps |
| renseigné | renseigné | Execute-actions | Template de notification de workflow, avec votre message en corps |

**Mode par défaut** (sans `message`) : délègue à l'`EmailTemplateProvider` de Keycloak
(`sendVerifyEmail`, ou `sendExecuteActions` lorsque `link_actions` est renseigné). L'email est celui
qu'envoie l'API Admin native : toute personnalisation de thème déjà en place continue de fonctionner
telle quelle.

**Mode message personnalisé** (avec `message`) : rend le template de notification de workflow
(`workflow-notification.ftl`, celui utilisé par `notify-user`) avec votre message en corps, après
remplacement des [variables de template](#variables-de-template) dans `message` et dans `subject`.

Dans ce mode, `subject` est résolu comme celui de `notify-user` : les variables sont remplacées
d'abord, puis le résultat est recherché comme clé dans le bundle de messages du thème. Si aucune
clé ne correspond, la valeur est utilisée telle quelle comme sujet. Les deux formes fonctionnent
donc :

```yaml
subject: emailVerificationSubject                  # résolu depuis le bundle de messages du thème
subject: Validation de votre compte ${realm.name}  # utilisé comme texte littéral
```

## Variables de template

Les variables suivantes sont utilisables dans `message`, `subject` et `redirect_uri` :

| Variable | Valeur |
| --- | --- |
| `${link}` | Le lien d'action signé. **Non disponible dans `redirect_uri`**, qui est résolue et validée avant la génération du lien. |
| `${user.<attribut>}` | Première valeur de l'attribut utilisateur `<attribut>`, comme avec `notify-user`. Couvre les champs de profil (`username`, `email`, `firstName`, `lastName`) et les attributs personnalisés. |
| `${realm.name}` | Nom technique du realm. |
| `${realm.displayName}` | Nom d'affichage du realm. |
| `${realm.frontendUrl}` | La `frontendUrl` configurée sur le realm, si elle existe. |
| `${realm.baseUrl}` | URL de base calculée de Keycloak, par exemple `https://keycloak.example.com/realms`. |
| `${realmFullBaseUrl}` | URL complète du realm, incluant son nom, par exemple `https://keycloak.example.com/realms/myrealm`. |

Une variable qui ne peut pas être résolue reste telle quelle dans le résultat : recherchez un
`${...}` littéral dans un email reçu si une valeur semble manquante.

Lire un attribut utilisateur **personnalisé** (non déclaré dans le profil utilisateur du realm)
suppose en plus que la politique d'attributs non gérés (unmanaged attributes) du realm l'autorise.
Sans cela, `${user.department}` et les variables similaires ne sont pas résolues.

## Exemples

Workflow d'onboarding complet : message personnalisé avec un lien valable 48 heures, redirection
vers l'espace utilisateur, et réinitialisation de `emailVerified` pour forcer la confirmation
d'adresse.

```yaml
name: Onboarding new users
on: user-created
steps:
  - uses: send-verify-email
    with:
      subject: Validation de votre compte ${realm.name}
      lifespan: "172800"
      reset_email_verification: true
      client_id: account
      redirect_uri: ${realmFullBaseUrl}/account
      message: >-
        <p>Bonjour ${user.firstName} ${user.lastName},</p>

        <p>Un compte a été créé pour vous par votre administrateur.</p>

        <p><a href="${link}">Cliquez ici</a> pour vérifier votre adresse email, définir
        votre mot de passe et activer votre compte. Ce lien est valable 48 heures.</p>

        <p>Passé ce délai, vous pouvez toujours activer votre compte depuis votre
        <a href="${realmFullBaseUrl}/account">espace utilisateur</a>, avec le nom
        d'utilisateur « ${user.username} » ou votre adresse email, et le mot de passe
        temporaire défini par votre administrateur, ou via le lien « Mot de passe
        oublié ».</p>

        <p>Cordialement,<br/>L'équipe technique</p>
```

Invitation qui impose à l'utilisateur de définir un mot de passe et de vérifier son adresse
lorsqu'il suit le lien, envoyée avec l'email execute-actions standard du thème :

```yaml
name: Invite new users
on: user-created
steps:
  - uses: send-verify-email
    with:
      link_actions:
        - UPDATE_PASSWORD
        - VERIFY_EMAIL
```

D'autres définitions prêtes à poster sont disponibles dans [`docs/examples/`](docs/examples/).

## Comportement et limites

- **Une URL publique statique est obligatoire.** Un step de workflow s'exécute hors d'une requête
  HTTP entrante, qu'il soit déclenché par un événement comme `user-created` ou par une
  planification : il n'y a donc aucune URI de requête à partir de laquelle construire le lien. Le
  step utilise la `frontendUrl` du realm ou, si elle n'est pas valide ou absente, le `--hostname`
  complet de Keycloak. La création du workflow échoue avec une erreur explicite si aucun des deux
  n'est configuré, plutôt que de produire un lien cassé ou relatif.
- **Les utilisateurs non éligibles sont ignorés.** L'éligibilité est déléguée à
  `UserResource.verifySendEmailParams`, qui exige un utilisateur actif et doté d'une adresse email.
  Si l'une des deux conditions manque, le moteur de workflows intercepte et journalise l'erreur :
  aucun email n'est envoyé, et rien d'autre (création de l'utilisateur incluse) n'est perturbé.
- **Un échec d'envoi ne fait pas échouer le workflow.** Une erreur SMTP est journalisée au niveau
  `ERROR` et le workflow continue. Surveillez le log serveur pour
  `Failed to send verify email to user ...`.
- **`reset_email_verification` s'applique avant l'envoi** et n'est pas annulé si l'envoi échoue
  ensuite. L'utilisateur reste alors avec `emailVerified = false` et la required action
  `VERIFY_EMAIL`, ce qui le bloque à la connexion tant qu'aucun lien ne lui parvient. Relancez le
  workflow, ou passez par l'API Admin, pour lui en envoyer un nouveau.
- **Le mode message personnalisé ignore les templates verify-email et execute-actions du thème.**
  Il rend le template de notification de workflow à la place : adaptez votre HTML en conséquence.

## Dépannage

| Symptôme | Cause probable |
| --- | --- |
| `send-verify-email` est absent de l'onglet Provider info du realm master ou de `serverinfo` | Le JAR n'est pas dans `providers/`, ou `bin/kc.sh build` n'a pas été relancé après la copie. |
| Aucun email, et aucune erreur `Failed to send verify email` dans le log | L'utilisateur est désactivé ou n'a pas d'adresse email (voir [Comportement et limites](#comportement-et-limites)). |
| `Failed to send verify email to user ...` dans le log | Configuration SMTP du realm absente ou erronée. Testez-la depuis **Realm settings → Email**. |
| `send-verify-email requires a configured Keycloak hostname` | Définissez la `frontendUrl` du realm ou configurez `--hostname` de Keycloak sous forme d'URL complète. |
| Les liens pointent vers le mauvais hôte (une adresse interne, par exemple) | Définissez la `frontendUrl` du realm, ou l'option `hostname` de Keycloak, sur l'URL joignable depuis l'extérieur. |
| L'email contient un `${user.quelquechose}` littéral | Variable inconnue, ou attribut personnalisé bloqué par la politique d'attributs non gérés du realm. |
| `400 Bad Request` à la création du workflow | `client_id` manquant ou inconnu, URI de redirection invalide, URL publique de base absente, `lifespan` invalide, required action inconnue dans `link_actions`, ou paramètre de step inconnu. Le corps de la réponse nomme la valeur fautive. |

## Contribuer

Les contributions sont les bienvenues. Voir [CONTRIBUTING.FR.md](docs/fr/CONTRIBUTING.FR.md) pour
l'installation locale, les conventions de code, la structure des tests et le processus de pull
request. Les changements notables sont consignés dans le [changelog](CHANGELOG.md) (en anglais).

## Sécurité

Merci de ne pas signaler de vulnérabilité via une issue publique. Voir
[SECURITY.FR.md](docs/fr/SECURITY.FR.md) pour le processus de divulgation.

## Licence

Distribué sous [licence Apache 2.0](LICENSE).
