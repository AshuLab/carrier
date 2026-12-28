import Foundation

/// How a person installs an agent that is not on this Mac: Carrier shows it and never runs it.
public struct AgentInstall: Equatable {
    /// The line its maker gives; nil when it gives none, and its page says how.
    public let command: String?
    public let page: URL
}

/// The makers' own install lines and pages, or the npm package the ACP registry names (read 2026-12-28); nothing a host or a file says is ever part of one.
private let installs: [String: (command: String?, page: String)] = [
    "claude": (onboardingToolCommand(.claude, .missing), "https://claude.com/product/claude-code"),
    "codex": (onboardingToolCommand(.codex, .missing), "https://github.com/openai/codex"),
    "agy": ("curl -fsSL https://antigravity.google/cli/install.sh | bash", "https://antigravity.google/docs/cli"),
    "opencode": ("curl -fsSL https://opencode.ai/install | bash", "https://opencode.ai/docs"),
    "copilot": ("npm install -g @github/copilot", "https://github.com/features/copilot/cli/"),
    "kilo": ("npm install -g @kilocode/cli", "https://kilo.ai/"),
    "goose": ("curl -fsSL https://github.com/aaif-goose/goose/releases/download/stable/download_cli.sh | bash", "https://github.com/block/goose"),
    "qwen": ("npm install -g @qwen-code/qwen-code", "https://github.com/QwenLM/qwen-code"),
    "cursor-agent": ("curl https://cursor.com/install -fsS | bash", "https://cursor.com/docs/cli/acp"),
    "grok": ("npm install -g @xai-official/grok", "https://x.ai/cli"),
    "muse": ("curl -fsSL https://dev.meta.ai/install.sh | bash", "https://dev.meta.ai/docs/muse-code"),
    "gemini": ("npm install -g @google/gemini-cli", "https://geminicli.com"),
    "kimi": ("curl -fsSL https://code.kimi.com/kimi-code/install.sh | bash", "https://github.com/MoonshotAI/kimi-code"),
    "droid": ("npm install -g droid", "https://factory.ai/product/cli"),
    "kiro-cli": ("curl -fsSL https://cli.kiro.dev/install | bash", "https://kiro.dev/docs/cli/"),
    "cline": ("npm install -g cline", "https://cline.bot/cli"),
    "auggie": ("npm install -g @augmentcode/auggie", "https://github.com/augmentcode/auggie"),
    "devin": ("curl -fsSL https://cli.devin.ai/install.sh | bash", "https://docs.devin.ai/cli"),
    "junie": ("curl -fsSL https://junie.jetbrains.com/install.sh | bash", "https://junie.jetbrains.com"),
    "vibe-acp": ("curl -LsSf https://mistral.ai/vibe/install.sh | bash", "https://github.com/mistralai/mistral-vibe"),
    "amp-acp": (nil, "https://github.com/tao12345666333/amp-acp"),
    "pi-acp": ("npm install -g pi-acp", "https://github.com/svkozak/pi-acp"),
    "qodercli": ("npm install -g @qoder-ai/qodercli", "https://qoder.com"),
    "codebuddy": ("npm install -g @tencent-ai/codebuddy-code", "https://www.codebuddy.cn/cli/"),
    "code-acp": ("npm install -g @minimax-ai/code-acp", "https://agent.minimax.io"),
    "deepagents-acp": ("npm install -g deepagents-acp", "https://github.com/langchain-ai/deepagentsjs"),
    "glm-acp-agent": ("npm install -g glm-acp-agent", "https://github.com/stefandevo/glm-acp-agent"),
    "autohand": ("curl -fsSL https://autohand.ai/install.sh | bash", "https://github.com/autohandai/code-cli"),
    "corust-agent-acp": (nil, "https://github.com/Corust-ai/corust-agent-release"),
    "crow-cli": ("uv tool install crow-cli", "https://github.com/crow-cli/crow-cli"),
    "dimcode": ("npm install -g dimcode", "https://dimagent.cn/"),
    "dirac": ("npm install -g dirac-cli", "https://github.com/dirac-run/dirac"),
    "harn": ("curl -fsSL https://harnlang.com/install.sh | sh", "https://github.com/burin-labs/harn"),
    "kimchi": ("brew install getkimchi/tap/kimchi", "https://github.com/getkimchi/kimchi"),
    "sigit": ("npm install -g @smbcloud/sigit", "https://github.com/getsigit/sigit"),
    "stakpak": ("curl -sSL https://stakpak.dev/install.sh | sh", "https://github.com/stakpak/agent"),
    "vtcode": ("brew install vinhnx/tap/vtcode", "https://github.com/vinhnx/VTCode"),
]

/// How to install an agent, by its harness; nil for an `acp` account, which is whatever its person wrote.
public func agentInstall(_ harness: String) -> AgentInstall? {
    installs[harness].flatMap { found in URL(string: found.page).map { AgentInstall(command: found.command, page: $0) } }
}
