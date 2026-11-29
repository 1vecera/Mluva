//! Every way Mluva reaches an agent session, behind one discovery pass and one delivery call.
//!
//! Each transport finds the sessions it can see and delivers only at the level it has been
//! verified to reach ([`mluva_core::agent_target::Route::delivery`]). Discovery joins the
//! sightings of one session, so a Claude Code session in a Herdr pane is one target whatever
//! sees it. Delivery picks the transport from the target itself; a target no transport reaches
//! is draft only and nothing connects for it.
//!
//! Every transport keeps the same guarantees: it re-checks the exact session immediately before
//! writing, refuses rather than retargets a replaced one, never writes again after an uncertain
//! write, and reads no terminal content, clipboard or focus.
use crate::{
    claude_desktop, claude_inbox,
    claude_sessions::{self, ClaudeRegistry},
    codex::{self, server::Servers, threads::CodexThreads},
    herdr::{self, CodexNames},
};
use mluva_core::agent_voice::{MAX_MESSAGE_BYTES, Route, SendOutcome, Submission, Target};
use std::{
    future::Future,
    path::PathBuf,
    pin::Pin,
    sync::{Arc, Mutex},
};
use tokio_util::sync::CancellationToken;

/// At most this many Herdr servers are asked per pass.
const MAX_HERDR_SERVERS: usize = 16;

/// What one discovery pass may read.
#[derive(Clone, Default)]
pub struct Sources {
    /// Local Herdr sockets, from [`herdr::socket_candidates`].
    pub herdr: Vec<PathBuf>,
    /// Claude Code's own session registry, when this account has a Claude Code configuration.
    pub claude: Option<Arc<Mutex<ClaudeRegistry>>>,
    /// Live Codex threads, found through their writer locks and an app server.
    pub codex: Option<Arc<tokio::sync::Mutex<CodexThreads>>>,
    /// Codex's session index, which names Codex threads in Herdr panes and outside them; read
    /// once per pass, and then only what was appended.
    pub codex_names: Option<Arc<Mutex<CodexNames>>>,
    /// Live Antigravity CLI sessions.
    pub antigravity: Option<Arc<tokio::sync::Mutex<crate::antigravity::AntigravitySessions>>>,
    /// Antigravity conversation titles from `conversation_summaries.db`.
    pub antigravity_titles: Option<Arc<Mutex<crate::antigravity::AntigravityTitles>>>,
    /// OpenCode session titles from `opencode.db`.
    pub opencode_titles: Option<Arc<Mutex<crate::opencode::OpenCodeTitles>>>,
    /// Offer desktop app surfaces, such as a new Claude chat, when their app is installed.
    pub apps: bool,
}

/// One discovery pass over every source.
#[derive(Clone, Debug, Default)]
pub struct Found {
    /// Herdr's panes in order, then sessions Herdr does not show in the order they started,
    /// then desktop app surfaces.
    pub targets: Vec<Target>,
    /// Some Herdr server answered.
    pub herdr: bool,
    /// Some Herdr server offers guarded prompts.
    pub guarded: bool,
    /// What Herdr Core calls this computer, for telling its sessions from another machine's;
    /// empty when no Herdr Core says.
    pub machine: String,
    pub errors: Vec<String>,
}

impl Found {
    /// The panel's line for what discovery found; it names a transport only when one matters.
    pub fn summary(&self) -> String {
        if self.targets.is_empty() {
            return self.errors.last().cloned().unwrap_or_else(|| {
                "No sessions found. Start Claude Code, Codex, Antigravity, or OpenCode, then refresh.".into()
            });
        }
        if self.targets.iter().any(Target::has_transport) {
            "Local agents · press to start and again to stop and deliver".into()
        } else if self.herdr && !self.guarded {
            "Herdr needs the guarded prompt integration. Sending is unavailable.".into()
        } else {
            "No session can be reached yet, so dictation keeps a draft in Mluva.".into()
        }
    }
}

/// Discover every session the sources can see. Herdr is only ever asked to list, and the
/// registry is read on a blocking thread. `None` when cancelled.
pub async fn discover(sources: Sources, cancel: &CancellationToken) -> Option<Found> {
    let (names, agy_titles, opencode_titles) = {
        let codex_names = sources.codex_names.clone();
        let agy_titles_arc = sources.antigravity_titles.clone();
        let opencode_titles_arc = sources.opencode_titles.clone();
        tokio::task::spawn_blocking(move || {
            let names = codex_names
                .and_then(|index| index.lock().ok().map(|mut i| i.refresh().clone()))
                .unwrap_or_default();
            let agy_titles = agy_titles_arc
                .and_then(|titles| titles.lock().ok().map(|mut t| t.refresh().clone()))
                .unwrap_or_default();
            let opencode_titles = opencode_titles_arc
                .and_then(|titles| titles.lock().ok().map(|mut t| t.refresh().clone()))
                .unwrap_or_default();
            (names, agy_titles, opencode_titles)
        })
        .await
        .unwrap_or_default()
    };
    let herdr = async {
        let mut found = Found::default();
        for path in sources.herdr.into_iter().take(MAX_HERDR_SERVERS) {
            match herdr::discover_named(&path, &names, &agy_titles, &opencode_titles).await {
                Ok(discovery) => {
                    found.herdr = true;
                    found.guarded |= discovery.guarded;
                    if found.machine.is_empty() {
                        found.machine = discovery.machine.unwrap_or_default();
                    }
                    found.targets.extend(discovery.targets);
                }
                Err(error) => found.errors.push(error.to_string()),
            }
        }
        found
    };
    let claude = async {
        let Some(registry) = sources.claude else {
            return vec![];
        };
        tokio::task::spawn_blocking(move || {
            registry
                .lock()
                .map(|mut registry| registry.sessions())
                .unwrap_or_default()
        })
        .await
        .unwrap_or_default()
    };
    let codex = async {
        let (Some(threads), Some(servers)) = (sources.codex, Servers::system()) else {
            return vec![];
        };
        threads.lock().await.discover(servers, &names).await
    };
    let antigravity = async {
        let Some(sessions) = sources.antigravity else {
            return vec![];
        };
        sessions.lock().await.discover().await
    };
    let apps = async { sources.apps && claude_desktop::installed().await };
    let (mut found, sessions, threads, agy_sessions, desktop) = tokio::select! {
        _ = cancel.cancelled() => return None,
        found = async { tokio::join!(herdr, claude, codex, antigravity, apps) } => found,
    };
    found.targets = claude_sessions::merge(std::mem::take(&mut found.targets), &sessions);
    found.targets = codex::threads::merge(std::mem::take(&mut found.targets), threads);
    found.targets = crate::antigravity::merge(std::mem::take(&mut found.targets), agy_sessions);
    if desktop {
        found.targets.push(claude_desktop::new_chat());
    }
    Some(found)
}

/// Resolves true once a queued message is taken into a turn, false when that is not seen.
pub type Taken = Pin<Box<dyn Future<Output = bool> + Send + 'static>>;

/// What one delivery attempt established.
pub struct Receipt {
    pub outcome: SendOutcome,
    /// For a message accepted into a queue: whether the agent goes on to take it.
    pub taken: Option<Taken>,
}

impl From<SendOutcome> for Receipt {
    fn from(outcome: SendOutcome) -> Self {
        Self {
            outcome,
            taken: None,
        }
    }
}

/// A boxed delivery future, so transports can be held behind one trait object.
pub type Delivering<'a> = Pin<Box<dyn Future<Output = Receipt> + Send + 'a>>;

/// A way to deliver a finished dictation to a target.
///
/// An implementation delivers once, to exactly the session the submission names, at the level
/// its [`Route`] promises: it re-checks that session immediately before writing and returns
/// [`SendOutcome::Rejected`] when anything differs, [`SendOutcome::Unconfirmed`] when some
/// input may have reached it, and it never writes the same submission again.
pub trait Transport: Sync {
    fn route(&self) -> Route;
    fn deliver<'a>(
        &'a self,
        submission: &'a Submission,
        cancel: &'a CancellationToken,
    ) -> Delivering<'a>;
}

/// Herdr's guarded prompt and receipt, at Send level.
pub struct HerdrTransport;

impl Transport for HerdrTransport {
    fn route(&self) -> Route {
        Route::Herdr
    }
    fn deliver<'a>(
        &'a self,
        submission: &'a Submission,
        cancel: &'a CancellationToken,
    ) -> Delivering<'a> {
        Box::pin(async move { herdr::submit(submission, cancel).await.into() })
    }
}

/// Claude Code's own per-session inbox, at Queue level.
pub struct ClaudeInboxTransport;

impl Transport for ClaudeInboxTransport {
    fn route(&self) -> Route {
        Route::ClaudeInbox
    }
    fn deliver<'a>(
        &'a self,
        submission: &'a Submission,
        cancel: &'a CancellationToken,
    ) -> Delivering<'a> {
        Box::pin(claude_inbox::submit(submission, cancel))
    }
}

/// A new Claude desktop chat opened by link, at Prefill level.
pub struct ClaudeNewChatTransport;

impl Transport for ClaudeNewChatTransport {
    fn route(&self) -> Route {
        Route::ClaudeNewChat
    }
    fn deliver<'a>(
        &'a self,
        submission: &'a Submission,
        cancel: &'a CancellationToken,
    ) -> Delivering<'a> {
        Box::pin(claude_desktop::submit(submission, cancel))
    }
}

/// Codex's own queue for a live thread, sent only if the thread is idle.
pub struct CodexQueueTransport;

impl Transport for CodexQueueTransport {
    fn route(&self) -> Route {
        Route::CodexQueue
    }
    fn deliver<'a>(
        &'a self,
        submission: &'a Submission,
        cancel: &'a CancellationToken,
    ) -> Delivering<'a> {
        Box::pin(codex::queue::submit(submission, cancel))
    }
}

/// Antigravity CLI's file-backed message store queue, at Queue level.
pub struct AntigravityQueueTransport;

impl Transport for AntigravityQueueTransport {
    fn route(&self) -> Route {
        Route::AntigravityQueue
    }
    fn deliver<'a>(
        &'a self,
        submission: &'a Submission,
        cancel: &'a CancellationToken,
    ) -> Delivering<'a> {
        Box::pin(crate::antigravity::submit(submission, cancel))
    }
}

/// Every transport this build carries.
const TRANSPORTS: &[&dyn Transport] = &[
    &HerdrTransport,
    &ClaudeInboxTransport,
    &ClaudeNewChatTransport,
    &CodexQueueTransport,
    &AntigravityQueueTransport,
];

/// Stop anything a transport started for this process, such as Mluva's Codex app server.
pub async fn shutdown() {
    if let Some(servers) = Servers::system() {
        servers.shutdown().await;
    }
}

/// The transport for a route; `None` for draft-only targets and routes this build lacks.
pub fn transport(route: Route) -> Option<&'static dyn Transport> {
    TRANSPORTS.iter().copied().find(|t| t.route() == route)
}

/// What every route requires before anything is written: a present session its route may
/// deliver to now, text that is neither empty nor too long, and no cancellation. Each transport
/// asks this again, so none can be reached without it.
pub(crate) fn admissible(submission: &Submission, cancel: &CancellationToken) -> bool {
    submission.target.can_receive()
        && !submission.text.trim().is_empty()
        && submission.text.len() <= MAX_MESSAGE_BYTES
        && !cancel.is_cancelled()
}

/// Deliver once through the target's own transport. A target no transport reaches is rejected
/// without connecting anywhere.
pub async fn deliver(submission: &Submission, cancel: &CancellationToken) -> Receipt {
    match transport(submission.target.route()).filter(|_| admissible(submission, cancel)) {
        Some(transport) => transport.deliver(submission, cancel).await,
        None => SendOutcome::Rejected.into(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use mluva_core::agent_voice::{AgentKind, AgentStatus, HerdrPane};

    fn target(guard: &str) -> Target {
        Target {
            herdr: Some(HerdrPane {
                socket: "/nonexistent/fixture/herdr.sock".into(),
                server_epoch: "epoch".into(),
                pane_id: "w1:p1".into(),
                guard: guard.into(),
            }),
            name: "fixture".into(),
            kind: AgentKind::ClaudeCode,
            status: AgentStatus::Idle,
            session_id: "fixture-session".into(),
            pid: 4_100,
            ..Target::default()
        }
    }

    #[test]
    fn every_route_with_a_delivery_level_has_exactly_one_transport() {
        for route in [
            Route::DraftOnly,
            Route::Herdr,
            Route::ClaudeInbox,
            Route::ClaudeNewChat,
            Route::CodexQueue,
            Route::AntigravityQueue,
        ] {
            let carried = TRANSPORTS.iter().filter(|t| t.route() == route).count();
            let expected =
                usize::from(route.delivery() != mluva_core::agent_voice::Delivery::DraftOnly);
            assert_eq!(carried, expected, "{route:?}");
        }
    }

    #[tokio::test]
    async fn a_target_no_transport_reaches_is_rejected_without_connecting() {
        for unreachable in [
            target(""),
            Target {
                herdr: None,
                ..target("")
            },
        ] {
            assert_eq!(unreachable.route(), Route::DraftOnly);
            let submission = Submission {
                id: "operation".into(),
                target: unreachable,
                text: "Synthetic message".into(),
            };
            assert_eq!(
                deliver(&submission, &CancellationToken::new())
                    .await
                    .outcome,
                SendOutcome::Rejected
            );
        }
    }

    #[test]
    fn the_summary_names_herdr_only_when_it_decides_sending() {
        let reachable = Found {
            targets: vec![target(&"a".repeat(64))],
            herdr: true,
            guarded: true,
            ..Found::default()
        };
        assert!(reachable.summary().starts_with("Local agents"));
        let old_herdr = Found {
            targets: vec![target("")],
            herdr: true,
            guarded: false,
            ..Found::default()
        };
        assert!(old_herdr.summary().contains("guarded prompt integration"));
        let outside = Found {
            targets: vec![Target {
                herdr: None,
                ..target("")
            }],
            ..Found::default()
        };
        assert!(outside.summary().contains("keeps a draft"));
        assert!(Found::default().summary().starts_with("No sessions found"));
    }
}
