package fr.julm.keycloak.providers.workflow.sendverifyemail;

import java.util.List;

import jakarta.ws.rs.core.Response;

import org.keycloak.representations.idm.UserRepresentation;
import org.keycloak.testframework.realm.UserBuilder;
import org.keycloak.testframework.util.ApiUtil;

import org.junit.jupiter.api.Test;

import fr.julm.keycloak.providers.workflow.sendverifyemail.support.AbstractSendVerifyEmailWorkflowTest;

import static org.hamcrest.MatcherAssert.assertThat;
import static org.hamcrest.Matchers.containsInAnyOrder;
import static org.hamcrest.Matchers.hasItem;
import static org.hamcrest.Matchers.not;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Tests the {@code link_actions} config: when set, the link must carry the listed required actions (claim {@code rqac})
 * regardless of {@code reset_email_verification}, as the native {@code invite-user} step does. When unset, the link
 * stays a verify-email token.
 *
 * <p>Abstract on purpose, see {@link SendVerifyEmailStepResetEmailVerificationScenario}.
 */
public abstract class SendVerifyEmailStepRequiredActionsScenario extends AbstractSendVerifyEmailWorkflowTest {

    private static final String REQUIRED_ACTIONS_CLAIM = "rqac";

    @Test
    public void embedsActionsInLinkWithoutResettingEmailVerification() throws Exception {
        createOnUserCreatedWorkflow(sendVerifyEmailStep()
                .withConfig("link_actions", "UPDATE_PASSWORD")
                .build());

        String userId = createVerifiedUser("alice", "alice@example.com");

        var message = findEmailByRecipient("alice@example.com");
        assertNotNull(message);
        String jwt = extractActionTokenJwt(message);
        assertNotNull(jwt);
        assertThat(decodeRequiredActions(jwt), containsInAnyOrder("UPDATE_PASSWORD"));

        UserRepresentation user = realm.admin().users().get(userId).toRepresentation();
        assertTrue(user.isEmailVerified());
        assertThat(user.getRequiredActions(), not(hasItem("VERIFY_EMAIL")));
    }

    @Test
    public void embedsActionsAndResetsEmailVerificationWhenBothConfigured() throws Exception {
        createOnUserCreatedWorkflow(sendVerifyEmailStep()
                .withConfig("link_actions", "UPDATE_PASSWORD", "VERIFY_EMAIL")
                .withConfig("reset_email_verification", "true")
                .build());

        String userId = createVerifiedUser("bob", "bob@example.com");

        var message = findEmailByRecipient("bob@example.com");
        assertNotNull(message);
        assertThat(decodeRequiredActions(extractActionTokenJwt(message)),
                containsInAnyOrder("UPDATE_PASSWORD", "VERIFY_EMAIL"));

        UserRepresentation user = realm.admin().users().get(userId).toRepresentation();
        assertFalse(user.isEmailVerified());
        assertThat(user.getRequiredActions(), hasItem("VERIFY_EMAIL"));
    }

    @Test
    public void keepsVerifyEmailLinkWhenActionsNotConfigured() throws Exception {
        createOnUserCreatedWorkflow(sendVerifyEmailStep().build());

        createVerifiedUser("carol", "carol@example.com");

        var message = findEmailByRecipient("carol@example.com");
        assertNotNull(message);
        String jwt = extractActionTokenJwt(message);
        assertNotNull(jwt);
        assertNull(decodeJwtPayload(jwt).get(REQUIRED_ACTIONS_CLAIM));
    }

    @SuppressWarnings("unchecked")
    private static List<String> decodeRequiredActions(String jwt) throws Exception {
        return (List<String>) decodeJwtPayload(jwt).get(REQUIRED_ACTIONS_CLAIM);
    }

    private String createVerifiedUser(String username, String email) {
        try (Response response = realm.admin().users().create(UserBuilder.create()
                .username(username)
                .email(email)
                .emailVerified(true)
                .build())) {
            return ApiUtil.getCreatedId(response);
        }
    }
}
