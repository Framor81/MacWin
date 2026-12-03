import unittest
from datetime import datetime
from pathlib import Path

from macgamebridge.commands import LaunchCommand, needs_running_steam
from macgamebridge.profiles import GameProfile
from macgamebridge.steam_session import last_login_state

LOG = """\
[2026-12-03 03:20:00] [Logged On, 4, 7] [U:1:1] RecvMsgClientLogOnResponse() : processing complete
[2026-12-03 03:34:00] [Logging Off, 4, 7] [U:1:1] LogOff()
[2026-12-03 03:37:11] [Connecting, 4, 0] [U:1:1] PingWebSocketCM() starting...
[2026-12-03 03:37:12] [Logging On, 4, 7] [U:1:1] RecvMsgClientLogOnResponse() : [U:1:1] 'OK'
[2026-12-03 03:37:12] [Logged On, 4, 7] [U:1:1] RecvMsgClientLogOnResponse() : processing complete
[2026-12-03 03:37:12] CClientJobGetClientUpdateHosts: cached version not expired
"""


def profile(launch: dict) -> GameProfile:
    return GameProfile(
        id="game",
        name="Game",
        steam_app_ids={"game": 1},
        native_macos=False,
        listed_windows_requirement="Windows 10",
        preferred_backend="sikarugir",
        graphics=[],
        risk_notes=[],
        launch=launch,
    )


def command(*argv: str) -> LaunchCommand:
    return LaunchCommand(env={}, argv=list(argv), cwd=Path("."), log_path=Path("log"))


class SteamSessionTests(unittest.TestCase):
    def test_latest_state_wins(self) -> None:
        self.assertEqual(last_login_state(LOG), "Logged On")

    def test_logged_off_after_last_logon(self) -> None:
        self.assertEqual(last_login_state(LOG.split("[2026-12-03 03:37")[0]), "Logging Off")

    def test_ignores_states_before_steam_started(self) -> None:
        since = datetime(2026, 12, 3, 3, 40)
        self.assertIsNone(last_login_state(LOG, since))

    def test_direct_executable_needs_running_steam(self) -> None:
        self.assertTrue(needs_running_steam(profile({"steam_required": True}), command("wine", "game.exe")))

    def test_applaunch_lets_steam_handle_sign_in(self) -> None:
        launch = command("wine", "steam.exe", "-applaunch", "1")
        self.assertFalse(needs_running_steam(profile({"steam_required": True}), launch))

    def test_profiles_can_opt_out(self) -> None:
        self.assertFalse(needs_running_steam(profile({"steam_required": False}), command("wine", "game.exe")))


if __name__ == "__main__":
    unittest.main()
