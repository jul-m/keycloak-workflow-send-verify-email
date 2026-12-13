package fr.julm.keycloak.providers.workflow.sendverifyemail;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.Map;
import java.util.Set;
import java.util.function.Function;
import java.util.stream.Collectors;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.keycloak.component.ComponentModel;
import org.keycloak.models.ModelException;
import org.keycloak.models.workflow.ResourceType;
import org.keycloak.provider.ProviderConfigProperty;

class SendVerifyEmailStepProviderFactoryTest {

    private final SendVerifyEmailStepProviderFactory factory = new SendVerifyEmailStepProviderFactory();

    @Test
    void exposesTheWorkflowStepMetadata() {
        assertEquals("send-verify-email", factory.getId());
        assertEquals(Set.of(ResourceType.USERS), factory.getSupportedResourceTypes());
    }

    @Test
    void exposesOptionalConfigurationProperties() {
        Map<String, ProviderConfigProperty> properties = factory.getConfigProperties().stream()
                .collect(Collectors.toMap(property -> property.getName(), Function.identity()));

        assertTrue(properties.keySet().containsAll(Set.of(
            "link_actions", "message", "subject", "client_id", "redirect_uri", "lifespan",
            "reset_email_verification")));
        assertEquals(ProviderConfigProperty.BOOLEAN_TYPE,
            properties.get("reset_email_verification").getType());
    }

    @Test
    void acceptsBaseUrlWhoseHostNameContainsAnUnderscore() {
        assertNotNull(SendVerifyEmailStepProvider.parseBaseUri("http://keycloak_server:8080"));
        assertNull(SendVerifyEmailStepProvider.parseBaseUri("keycloak_server:8080"));
        assertNull(SendVerifyEmailStepProvider.parseBaseUri("https:///auth"));
    }

    @ParameterizedTest
    @ValueSource(strings = {"48h", "0", "-60", " 3600"})
    void rejectsInvalidLifespan(String lifespan) {
        ComponentModel model = new ComponentModel();
        model.put("lifespan", lifespan);

        ModelException error = assertThrows(ModelException.class,
                () -> factory.validateConfiguration(null, null, model));
        assertTrue(error.getMessage().contains("lifespan"));
    }
}
