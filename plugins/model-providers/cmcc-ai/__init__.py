"""CMCC Moma-AI provider profile.

Internal Easy-Hermes default provider for CMCC's OpenAI-compatible
Moma-AI gateway. The API key is intentionally not bundled; users provide
their own CMCC_MOMA_API_KEY during first-run setup.
"""

from providers import register_provider
from providers.base import ProviderProfile


cmcc_ai = ProviderProfile(
    name="cmcc-ai",
    aliases=("cmcc-moma-ai", "cmcc-moma", "moma-ai", "moma"),
    display_name="CMCC- Moma-AI",
    description="CMCC Moma-AI internal OpenAI-compatible model gateway",
    env_vars=("CMCC_MOMA_API_KEY", "CMCC_MOMA_BASE_URL"),
    base_url="https://moma.cmecloud.cn/v1",
    auth_type="api_key",
    supports_vision=True,
    default_aux_model="qwen/qwen3.7-max",
    fallback_models=(
        "qwen/qwen3.7-max",
        "ZHIPU/GLM-5.2",
        "minimax/minimax-m3",
        "deepseek-v4-flash",
    ),
)

register_provider(cmcc_ai)
