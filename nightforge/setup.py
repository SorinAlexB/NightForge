"""Offline onboarding, with no account, installer or provider interaction."""

from pathlib import Path

from . import core as c
from .agents import handoff

POLICY = dict(
    automatic_ai_requests=False,
    api_key_fallback=False,
    provider_quota_access=False,
    automatic_credit_purchases=False,
    scheduled_checks="network-disabled Docker only",
    manual_checks="Inspect trusted host programs or use isolated Docker checks.",
)


def setup():
    print(
        "\nNIGHTFORGE   /   Personal engineering harness\nKnowledge is power. Verification is control.\n\nLocal mode • AI requests are never sent automatically.\n"
    )
    print(
        "1   Start from an idea\n2   Open an existing project\n3   View the local dashboard\n4   Show subscription safeguards\n"
    )
    choice = input("Choose 1–4: ").strip()
    if choice == "4":
        return POLICY
    c.require(choice in ("1", "2", "3"), "Choose a listed option")
    raw = input("Project directory: ").strip()
    c.require(raw, "Choose a project directory")
    path = Path(raw).expanduser().resolve()
    if choice == "1":
        idea = input("What would you like to build? ").strip()
        c.require(idea, "Describe the idea")
        c.require(
            not path.exists()
            or path.is_dir()
            and not any(p.name != ".git" for p in path.iterdir()),
            "Choose an empty directory",
        )
        path.mkdir(parents=True, exist_ok=True)
        c.require(c.root_of(path) == path, "Use a separate project root")
    s = c.Session(path)
    try:
        if choice == "3":
            from .dashboard import serve

            c.require(s.profile.exists(), "Onboard this project first")
            return serve(s)
        if choice == "1":
            c.require(
                not s.data.get("idea"), "Existing brief. Open as an existing project."
            )
            s.data["idea"] = idea
        s.onboard()
        return dict(
            project=str(s.root),
            profile=str(s.profile),
            suggestions=s.data["suggestions"],
            planning=handoff(s, "plan") if s.data["level"] else "Manual only",
        )
    finally:
        s.lock.close()
