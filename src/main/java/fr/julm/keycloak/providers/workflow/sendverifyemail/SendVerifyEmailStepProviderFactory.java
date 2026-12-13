package fr.julm.keycloak.providers.workflow.sendverifyemail;

import java.util.List;
import java.util.Set;

import org.keycloak.authentication.requiredactions.util.RequiredActionsValidator;
import org.keycloak.component.ComponentModel;
import org.keycloak.models.ClientModel;
import org.keycloak.models.KeycloakSession;
import org.keycloak.models.ModelException;
import org.keycloak.models.RealmModel;
import org.keycloak.models.workflow.ResourceType;
import org.keycloak.models.workflow.WorkflowStepProviderFactory;
import org.keycloak.protocol.oidc.utils.RedirectUtils;
import org.keycloak.provider.ProviderConfigProperty;

/**
 * Factory for the {@code send-verify-email} workflow step. Registered via
 * {@code META-INF/services/org.keycloak.models.workflow.WorkflowStepProviderFactory} and
 * discovered by Keycloak's SPI loader.
 */
public class SendVerifyEmailStepProviderFactory implements WorkflowStepProviderFactory<SendVerifyEmailStepProvider> {

    public static final String ID = "send-verify-email";

    @Override
    public SendVerifyEmailStepProvider create(KeycloakSession session, ComponentModel model) {
        return new SendVerifyEmailStepProvider(session, model);
    }

    @Override
    public String getId() {
        return ID;
    }

    @Override
    public Set<ResourceType> getSupportedResourceTypes() {
        return Set.of(ResourceType.USERS);
    }

    @Override
    public String getHelpText() {
        return "Sends the workflow user a verify-email link, or an execute-actions link when link_actions is set";
    }

    // ModelException, not ComponentValidationException: Keycloak 26.7 answers 500 to the latter.
    @Override
    public void validateConfiguration(KeycloakSession session, RealmModel realm, ComponentModel model) {
        validateLifespan(model.get("lifespan"));

        String clientId = model.get("client_id");
        String redirectUri = model.get("redirect_uri");
        if (redirectUri != null && clientId == null) {
            throw new ModelException("'redirect_uri' requires 'client_id' to be set");
        }
        if (clientId != null) {
            ClientModel client = realm.getClientByClientId(clientId);
            if (client == null) {
                throw new ModelException("Client '" + clientId + "' does not exist");
            }
            if (redirectUri != null && !redirectUri.contains("${")
                    && RedirectUtils.verifyRedirectUri(session, redirectUri, client) == null) {
                throw new ModelException(
                        "'redirect_uri' is not a valid redirect URI for client '" + clientId + "'");
            }
        }

        List<String> actions = model.getConfig().get(SendVerifyEmailStepProvider.CONFIG_LINK_ACTIONS);
        if (actions != null && !RequiredActionsValidator.validRequiredActions(session, actions)) {
            throw new ModelException("Invalid required action configured for 'link_actions'");
        }

        if (SendVerifyEmailStepProvider.resolveBaseUri(realm) == null) {
            throw new ModelException(SendVerifyEmailStepProvider.HOSTNAME_NOT_CONFIGURED_MESSAGE);
        }
    }

    private static void validateLifespan(String lifespan) {
        if (lifespan == null || lifespan.isBlank()) {
            return;
        }
        try {
            if (Integer.parseInt(lifespan) > 0) {
                return;
            }
        } catch (NumberFormatException e) {
            // Reported below, like a non-positive value.
        }
        throw new ModelException("'lifespan' must be a positive number of seconds");
    }

    @Override
    public List<ProviderConfigProperty> getConfigProperties() {
        return List.of(
                property(SendVerifyEmailStepProvider.CONFIG_LINK_ACTIONS, "Required link actions",
                        "Optional required actions (e.g. UPDATE_PASSWORD, VERIFY_EMAIL) applied when the user follows the link. "
                                + "When set, the link is an execute-actions link instead of a verify-email link, "
                                + "independently of reset_email_verification.",
                        ProviderConfigProperty.MULTIVALUED_LIST_TYPE),
                property("message", "Message", "Optional custom message. Supports ${link} and user./realm. properties.", ProviderConfigProperty.STRING_TYPE),
                property("subject", "Subject", "Optional message key used as the email subject in custom-message mode.", ProviderConfigProperty.STRING_TYPE),
                property("client_id", "Client ID", "Optional client ID used to validate the redirect URI and set the action-token client.", ProviderConfigProperty.STRING_TYPE),
                property("redirect_uri", "Redirect URI", "Optional redirect URI validated against the selected client.", ProviderConfigProperty.STRING_TYPE),
                property("lifespan", "Lifespan", "Optional action-token lifespan in seconds.", ProviderConfigProperty.STRING_TYPE),
                property("reset_email_verification", "Reset email verification", "If enabled, sets emailVerified to false and adds the VERIFY_EMAIL required action.", ProviderConfigProperty.BOOLEAN_TYPE));
    }

    private static ProviderConfigProperty property(String name, String label, String helpText, String type) {
        return new ProviderConfigProperty(name, label, helpText, type, null);
    }
}
