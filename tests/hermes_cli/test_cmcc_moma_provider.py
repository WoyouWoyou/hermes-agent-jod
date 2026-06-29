from hermes_cli.model_switch import switch_model
from hermes_cli.providers import determine_api_mode, get_label, resolve_provider_full


def test_cmcc_moma_provider_resolves_as_builtin():
    provider = resolve_provider_full("cmcc-ai")

    assert provider is not None
    assert provider.id == "cmcc-ai"
    assert provider.name == "CMCC- Moma-AI"
    assert provider.api_key_env_vars == ("CMCC_MOMA_API_KEY",)
    assert provider.base_url == "https://moma.cmecloud.cn/v1"
    assert provider.base_url_env_var == "CMCC_MOMA_BASE_URL"
    assert resolve_provider_full("cmcc-moma-ai").id == "cmcc-ai"
    assert get_label("moma") == "CMCC- Moma-AI"
    assert determine_api_mode("cmcc-ai", provider.base_url) == "chat_completions"


def test_switch_model_accepts_explicit_cmcc_moma_provider(monkeypatch):
    monkeypatch.setattr("hermes_cli.model_switch.resolve_alias", lambda *a, **k: None)
    monkeypatch.setattr("hermes_cli.models.validate_requested_model", lambda *a, **k: {
        "accepted": True,
        "persist": True,
        "recognized": True,
        "message": None,
    })
    monkeypatch.setattr("hermes_cli.model_switch.get_model_info", lambda *a, **k: None)
    monkeypatch.setattr("hermes_cli.model_switch.get_model_capabilities", lambda *a, **k: None)
    monkeypatch.setattr(
        "hermes_cli.runtime_provider.resolve_runtime_provider",
        lambda *a, **k: {
            "api_key": "test-key",
            "base_url": "https://moma.cmecloud.cn/v1",
            "api_mode": "chat_completions",
        },
    )

    result = switch_model(
        raw_input="ZHIPU/GLM-5.2",
        current_provider="cmcc-ai",
        current_model="minimax/minimax-m3",
        explicit_provider="cmcc-ai",
    )

    assert result.success is True
    assert result.target_provider == "cmcc-ai"
    assert result.provider_label == "CMCC- Moma-AI"
    assert result.new_model == "ZHIPU/GLM-5.2"
    assert result.base_url == "https://moma.cmecloud.cn/v1"
    assert result.api_mode == "chat_completions"
