//! Provider drafts, guarded discovery and secure key saves on the GTK owner.
use crate::{
    async_runtime::DesktopRuntime,
    direct_choices::DirectChoices,
    local_model_settings::LocalModelSettings,
    settings_view::{SaveSettings, proposed_config},
};
use adw::prelude::*;
use mluva_core::{
    config::{AppConfig, valid_azure_region},
    text,
};
use mluva_providers::{
    catalog::{
        BENCHMARK_HEADER, BENCHMARK_ROWS, CatalogClient, CatalogRequest, Provider,
        SPEECH_PROVIDERS, WHY_LINES, WHY_NOTE, connection_hint,
    },
    credentials::{CloudProvider, CredentialStore},
    models::{Model, valid_identifier},
};
use serde_json::{Map, Value};
use std::{
    cell::{Cell, RefCell},
    path::PathBuf,
    rc::Rc,
    sync::Arc,
};

#[derive(Clone, PartialEq, Eq)]
enum ModelChoice {
    Default,
    Identifier(String),
    Manual,
}
pub struct ProviderSection {
    pub widget: adw::PreferencesGroup,
    pub provider_row: Rc<DirectChoices>,
    pub description: gtk::Label,
    pub api_key_entry: adw::PasswordEntryRow,
    pub key_hint: gtk::Label,
    pub region_entry: adw::EntryRow,
    pub region_hint: gtk::Label,
    pub mode_section: gtk::ListBoxRow,
    pub mode_title: gtk::Label,
    pub mode_row: Rc<DirectChoices>,
    pub mode_hint: gtk::Label,
    pub fixed_model_row: adw::ActionRow,
    pub model_row: adw::ComboRow,
    pub model_entry: adw::EntryRow,
    pub connection: adw::ActionRow,
    pub refresh_button: gtk::Button,
    pub advanced: adw::ExpanderRow,
    pub endpoint_entry: adw::EntryRow,
    pub key_entry: adw::EntryRow,
    pub preview: adw::ExpanderRow,
    pub chunk_row: adw::SpinRow,
    pub status: gtk::Label,
    pub local: Rc<LocalModelSettings>,
    pub why: adw::ExpanderRow,
    runtime: Rc<DesktopRuntime>,
    config: RefCell<AppConfig>,
    values: RefCell<Map<String, Value>>,
    models: RefCell<Vec<Model>>,
    catalog_loaded: Cell<bool>,
    client: RefCell<Option<Arc<CatalogClient>>>,
    choices: RefCell<Vec<ModelChoice>>,
    updating: Cell<bool>,
    changed: RefCell<Option<Rc<dyn Fn()>>>,
}
impl ProviderSection {
    pub fn new(config: &AppConfig, data: PathBuf, runtime: Rc<DesktopRuntime>) -> Rc<Self> {
        let widget = adw::PreferencesGroup::builder()
            .title("Speech recognition")
            .build();
        let owner = Rc::new_cyclic(|weak: &std::rc::Weak<Self>| {
            let target = weak.clone();
            let labels = SPEECH_PROVIDERS.map(|provider| provider.label);
            let badges: Vec<(usize, &str)> = SPEECH_PROVIDERS
                .iter()
                .enumerate()
                .filter(|(_, provider)| provider.suggested)
                .map(|(index, _)| (index, "Suggested"))
                .collect();
            // Six choices need two lines of three on the narrowest settings page.
            let provider_row = DirectChoices::wrapping(
                &labels,
                &badges,
                3,
                Rc::new(move |_| {
                    if let Some(owner) = target.upgrade() {
                        owner.provider_changed();
                    }
                }),
            );
            let choice = gtk::ListBoxRow::builder()
                .activatable(false)
                .selectable(false)
                .child(&provider_row.widget)
                .build();
            widget.add(&choice);
            let description = gtk::Label::builder()
                .xalign(0.0)
                .wrap(true)
                .margin_bottom(12)
                .build();
            description.add_css_class("caption");
            widget.add(&note_row(&description));
            let api_key_entry = adw::PasswordEntryRow::builder().title("API key").build();
            widget.add(&api_key_entry);
            let key_hint = gtk::Label::builder()
                .label("Saved securely in your desktop keyring when you leave this field or press Enter.")
                .xalign(0.0)
                .wrap(true)
                .margin_top(8)
                .build();
            key_hint.add_css_class("caption");
            widget.add(&note_row(&key_hint));
            let region_entry = adw::EntryRow::builder()
                .title("Azure Speech region")
                .build();
            widget.add(&region_entry);
            let region_hint = gtk::Label::builder()
                .label("The region of your Azure Speech resource, such as swedencentral. Streaming MAI-Transcribe-2 is served in swedencentral, centralus, eastus2 and southeastasia.")
                .xalign(0.0)
                .wrap(true)
                .margin_top(8)
                .build();
            region_hint.add_css_class("caption");
            widget.add(&note_row(&region_hint));
            let mode_title = gtk::Label::builder()
                .label("Mode and price per audio hour")
                .xalign(0.0)
                .margin_top(8)
                .build();
            mode_title.add_css_class("heading");
            let mode_target = weak.clone();
            // Each label carries its price, so the two wrap onto separate lines when narrow.
            let mode_row = DirectChoices::wrapping(
                &["Realtime", "Batch"],
                &[],
                2,
                Rc::new(move |_| {
                    if let Some(owner) = mode_target.upgrade() {
                        owner.mode_changed();
                    }
                }),
            );
            let mode_hint = gtk::Label::builder()
                .xalign(0.0)
                .wrap(true)
                .margin_bottom(8)
                .build();
            mode_hint.add_css_class("caption");
            // Title, choice and hint stay together in one row, in order, whatever follows.
            let mode_block = gtk::Box::new(gtk::Orientation::Vertical, 0);
            mode_block.append(&mode_title);
            mode_block.append(&mode_row.widget);
            mode_block.append(&mode_hint);
            let mode_section = note_row_for(&mode_block);
            widget.add(&mode_section);
            let fixed_model_row = adw::ActionRow::builder()
                .title("Model")
                .subtitle("Scribe v3 · live recognition")
                .build();
            widget.add(&fixed_model_row);
            let model_row = adw::ComboRow::builder()
                .title("Model")
                .enable_search(true)
                .use_subtitle(true)
                .subtitle_lines(0)
                .build();
            widget.add(&model_row);
            let model_entry = adw::EntryRow::builder()
                .title("Model ID / deployment alias")
                .build();
            widget.add(&model_entry);
            let connection = adw::ActionRow::builder()
                .title("Connection")
                .subtitle_lines(0)
                .build();
            let refresh_button = gtk::Button::builder()
                .label("Refresh")
                .valign(gtk::Align::Center)
                .tooltip_text("Refresh model availability without sending audio or text")
                .build();
            connection.add_suffix(&refresh_button);
            widget.add(&connection);
            let advanced = adw::ExpanderRow::builder()
                .title("Connection details")
                .subtitle("Endpoint and key variable name")
                .build();
            let endpoint_entry = adw::EntryRow::builder()
                .title("API base URL (include the API prefix)")
                .build();
            let key_entry = adw::EntryRow::builder()
                .title("API key environment variable · name only")
                .build();
            advanced.add_row(&endpoint_entry);
            advanced.add_row(&key_entry);
            advanced.add_row(&adw::ActionRow::builder().title("Keep keys in your secret manager").subtitle("Use HTTPS, or HTTP for a local server. Never put a key in the URL or these fields.").build());
            widget.add(&advanced);
            let preview = adw::ExpanderRow::builder()
                .title("Live speech previews")
                .build();
            let chunk_row = adw::SpinRow::builder()
                .title("Seconds per audio chunk")
                .adjustment(&gtk::Adjustment::new(0.0, 3.0, 30.0, 1.0, 5.0, 0.0))
                .build();
            preview.add_row(&chunk_row);
            preview.add_row(&adw::ActionRow::builder().title("Batch providers recognize again at Stop").subtitle("Shorter chunks update sooner but make more requests. Cloud previews can increase usage.").build());
            widget.add(&preview);
            let status = gtk::Label::builder()
                .xalign(0.0)
                .wrap(true)
                .margin_top(8)
                .margin_bottom(8)
                .build();
            status.add_css_class("caption");
            widget.add(&status);
            let target = weak.clone();
            let language_target = weak.clone();
            let local = LocalModelSettings::new(
                data,
                runtime.clone(),
                &config.local_model,
                &config.local_device,
                &config.language_code,
                Rc::new(move |identifier| {
                    if let Some(owner) = target.upgrade() {
                        let mut values = owner.values.borrow_mut();
                        values.insert("local_model".into(), Value::String(identifier.into()));
                        values.insert(
                            "local_device".into(),
                            Value::String(owner.local.device().into()),
                        );
                        drop(values);
                        owner.notify_changed();
                    }
                }),
                Rc::new(move |language| {
                    if let Some(owner) = language_target.upgrade() {
                        owner
                            .values
                            .borrow_mut()
                            .insert("language_code".into(), Value::String(language.into()));
                        owner.notify_changed();
                    }
                }),
            );
            widget.add(&local.widget);
            let why = why_providers();
            let why_group = adw::PreferencesGroup::new();
            why_group.add(&why);
            widget.add(&why_group);
            Self {
                widget,
                provider_row,
                description,
                api_key_entry,
                key_hint,
                region_entry,
                region_hint,
                mode_section,
                mode_title,
                mode_row,
                mode_hint,
                fixed_model_row,
                model_row,
                model_entry,
                connection,
                refresh_button,
                advanced,
                endpoint_entry,
                key_entry,
                preview,
                chunk_row,
                status,
                local,
                why,
                runtime,
                config: RefCell::new(config.clone()),
                values: RefCell::new(Map::new()),
                models: RefCell::new(Vec::new()),
                catalog_loaded: Cell::new(false),
                client: RefCell::new(None),
                choices: RefCell::new(Vec::new()),
                updating: Cell::new(true),
                changed: RefCell::new(None),
            }
        });
        let weak = Rc::downgrade(&owner);
        owner.model_row.connect_selected_notify(move |_| {
            if let Some(owner) = weak.upgrade() {
                owner.model_changed();
            }
        });
        let weak = Rc::downgrade(&owner);
        owner.model_entry.connect_changed(move |_| {
            if let Some(owner) = weak.upgrade()
                && !owner.updating.get()
            {
                let value = text::trim(&owner.model_entry.text()).to_owned();
                owner.values.borrow_mut().insert(
                    owner.provider().model_field.into(),
                    if value.is_empty() {
                        Value::Null
                    } else {
                        Value::String(value)
                    },
                );
                owner.notify_changed();
            }
        });
        let weak = Rc::downgrade(&owner);
        owner.chunk_row.connect_value_notify(move |row| {
            if let Some(owner) = weak.upgrade()
                && !owner.updating.get()
            {
                owner.values.borrow_mut().insert(
                    "transcription_chunk_seconds".into(),
                    Value::from(row.value() as i64),
                );
                owner.notify_changed();
            }
        });
        let weak = Rc::downgrade(&owner);
        owner.region_entry.connect_changed(move |entry| {
            if let Some(owner) = weak.upgrade()
                && !owner.updating.get()
            {
                // Azure shows "Sweden Central" but names the region swedencentral.
                let region = text::trim(&entry.text()).to_lowercase().replace(' ', "");
                owner
                    .values
                    .borrow_mut()
                    .insert("microsoft_region".into(), Value::String(region));
                owner.notify_changed();
            }
        });
        for (entry, field) in [
            (&owner.endpoint_entry, "transcription_base_url"),
            (&owner.key_entry, "transcription_api_key_env"),
        ] {
            let weak = Rc::downgrade(&owner);
            entry.connect_changed(move |entry| {
                if let Some(owner) = weak.upgrade()
                    && !owner.updating.get()
                {
                    owner.values.borrow_mut().insert(
                        field.into(),
                        Value::String(text::trim(&entry.text()).into()),
                    );
                    owner.reset_catalog();
                    owner.notify_changed();
                }
            });
        }
        let weak = Rc::downgrade(&owner);
        owner.refresh_button.connect_clicked(move |_| {
            if let Some(owner) = weak.upgrade() {
                owner.load_models();
            }
        });
        let weak = Rc::downgrade(&owner);
        owner.widget.connect_unmap(move |_| {
            if let Some(owner) = weak.upgrade() {
                owner.stop_lookup();
            }
        });
        owner.refresh_config(config);
        owner
    }
    pub fn on_change(&self, callback: Rc<dyn Fn()>) {
        self.changed.replace(Some(callback));
    }
    fn notify_changed(&self) {
        if !self.updating.get()
            && let Some(callback) = self.changed.borrow().clone()
        {
            callback();
        }
    }
    pub fn provider(&self) -> &'static Provider {
        &SPEECH_PROVIDERS[self.provider_row.selected()]
    }
    /// The edited settings. A region typed for Microsoft that is not a valid name must not block
    /// saving another provider, so there the saved region stands in for it.
    pub fn values(&self) -> Map<String, Value> {
        let mut values = self.values.borrow().clone();
        if self.provider().id != "microsoft"
            && values["microsoft_region"]
                .as_str()
                .is_some_and(|region| !region.is_empty() && !valid_azure_region(region))
        {
            values.insert(
                "microsoft_region".into(),
                Value::String(self.config.borrow().microsoft_region.clone()),
            );
        }
        values
    }
    pub fn is_ready(&self) -> bool {
        self.provider().id != "local" || self.local.is_ready()
    }

    pub fn refresh_config(&self, config: &AppConfig) {
        self.updating.set(true);
        self.stop_lookup();
        self.api_key_entry.set_text("");
        self.config.replace(config.clone());
        self.local.stop();
        self.local
            .languages
            .refresh(&config.language_code, &config.local_model);
        self.local
            .set_selection(&config.local_model, &config.local_device);
        let document = serde_json::to_value(config).unwrap();
        let mut names = vec![
            "transcription_provider",
            "transcription_base_url",
            "transcription_api_key_env",
        ];
        names.extend(SPEECH_PROVIDERS.iter().map(|provider| provider.model_field));
        names.extend([
            "local_device",
            "language_code",
            "transcription_chunk_seconds",
            "transcription_mode",
            "microsoft_region",
        ]);
        self.values.replace(
            names
                .into_iter()
                .map(|name| (name.into(), document[name].clone()))
                .collect(),
        );
        self.updating.set(true);
        self.provider_row.set_selected(
            SPEECH_PROVIDERS
                .iter()
                .position(|provider| {
                    Some(provider.id) == document["transcription_provider"].as_str()
                })
                .unwrap(),
        );
        self.endpoint_entry
            .set_text(document["transcription_base_url"].as_str().unwrap());
        self.key_entry
            .set_text(document["transcription_api_key_env"].as_str().unwrap());
        self.chunk_row
            .set_value(config.transcription_chunk_seconds as f64);
        self.region_entry.set_text(&config.microsoft_region);
        self.mode_row
            .set_selected(usize::from(config.transcription_mode == "batch"));
        self.updating.set(false);
        self.reset_catalog();
    }
    /// Choose a provider by its id, as a click on its choice does.
    pub fn select_provider(&self, id: &str) {
        let index = SPEECH_PROVIDERS
            .iter()
            .position(|provider| provider.id == id)
            .expect("a known speech provider");
        self.provider_row.set_selected(index);
    }
    fn mode_changed(&self) {
        if !self.updating.get() {
            self.values.borrow_mut().insert(
                "transcription_mode".into(),
                Value::String(["realtime", "batch"][self.mode_row.selected()].into()),
            );
            self.show_mode_hint();
            self.notify_changed();
        }
    }
    fn show_mode_hint(&self) {
        let provider = self.provider();
        let batch = self.mode_row.selected() == 1;
        let mut hint = String::from(if batch {
            "Batch sends the whole recording when you stop. Text appears after Stop, and it usually costs about half as much."
        } else {
            "Realtime shows words while you speak and sends audio as you record. If it cannot start or finish, Mluva recognizes the recording in batch and says so."
        });
        let note = provider.pricing.as_ref().and_then(|pricing| {
            if batch {
                pricing.batch_note
            } else {
                pricing.realtime_note
            }
        });
        if let Some(note) = note {
            hint.push(' ');
            hint.push_str(note);
        }
        self.mode_hint.set_label(&hint);
    }
    fn provider_changed(&self) {
        if !self.updating.get() {
            self.values.borrow_mut().insert(
                "transcription_provider".into(),
                Value::String(self.provider().id.into()),
            );
            self.reset_catalog();
            self.local.stop();
            self.local.refresh();
            self.notify_changed();
        }
    }
    fn reset_catalog(&self) {
        self.stop_lookup();
        self.models.borrow_mut().clear();
        self.catalog_loaded.set(false);
        let provider = self.provider();
        self.description.set_label(provider.description);
        let cloud = provider.cloud();
        show_note(&self.description, true);
        self.api_key_entry.set_visible(cloud.is_some());
        show_note(&self.key_hint, cloud.is_some());
        if let Some(cloud) = cloud {
            self.api_key_entry.set_title(match cloud {
                CloudProvider::ElevenLabs => "ElevenLabs API key",
                CloudProvider::Microsoft => "Azure Speech key",
                CloudProvider::Xai => "xAI API key",
                CloudProvider::Mistral => "Mistral API key",
            });
        }
        self.region_entry.set_visible(provider.id == "microsoft");
        show_note(&self.region_hint, provider.id == "microsoft");
        self.mode_section.set_visible(provider.pricing.is_some());
        self.mode_title.set_visible(provider.pricing.is_some());
        self.mode_hint.set_visible(provider.pricing.is_some());
        if let Some(pricing) = &provider.pricing {
            self.mode_row.buttons[0].set_label(&pricing.realtime_label());
            self.mode_row.buttons[1].set_label(&pricing.batch_label());
            self.show_mode_hint();
        }
        self.local.widget.set_visible(provider.id == "local");
        self.advanced.set_visible(provider.id == "litellm");
        self.preview.set_visible(provider.id == "litellm");
        self.refresh_button.set_visible(provider.id == "litellm");
        self.fixed_model_row.set_visible(false);
        self.model_row
            .set_visible(matches!(provider.id, "litellm" | "elevenlabs"));
        self.connection.set_visible(provider.id == "litellm");
        self.connection.set_subtitle(connection_hint(
            provider.id,
            self.values.borrow()["transcription_api_key_env"]
                .as_str()
                .unwrap(),
        ));
        self.status.set_label("");
        self.status.set_visible(false);
        if provider.id == "elevenlabs" {
            // Scribe v3 streams through Scribe v3 Live and v2 through Scribe v2 Realtime.
            self.models.replace(vec![
                Model {
                    id: "scribe_v3".into(),
                    identifier: "scribe_v3".into(),
                    name: "Scribe v3 · most accurate".into(),
                    is_default: true,
                    hidden: false,
                },
                Model {
                    id: "scribe_v2".into(),
                    identifier: "scribe_v2".into(),
                    name: "Scribe v2 · previous model".into(),
                    is_default: false,
                    hidden: false,
                },
            ]);
        }
        self.show_models();
        if provider.id != "litellm" {
            self.model_entry.set_visible(false);
        }
    }
    fn show_models(&self) {
        self.updating.set(true);
        let selected = self.values.borrow()[self.provider().model_field]
            .as_str()
            .map(str::to_owned);
        let selected_choice = selected
            .clone()
            .map_or(ModelChoice::Default, ModelChoice::Identifier);
        let mut choices = Vec::new();
        let mut labels = Vec::new();
        if let Some(default) = self.provider().default_label {
            choices.push(ModelChoice::Default);
            let label = default.to_owned();
            labels.push(label);
        }
        let models = self.models.borrow();
        let visible: Vec<_> = models
            .iter()
            .filter(|model| {
                !model.hidden
                    || selected.as_deref() == Some(&model.id)
                    || selected.as_deref() == Some(&model.identifier)
            })
            .collect();
        let current = visible.iter().copied().find(|model| {
            selected.as_deref() == Some(&model.id) || selected.as_deref() == Some(&model.identifier)
        });
        if let Some(selected) = &selected {
            choices.push(ModelChoice::Identifier(selected.clone()));
            labels.push(current.map_or_else(
                || {
                    if self.catalog_loaded.get() {
                        format!("{selected} · not listed")
                    } else {
                        selected.clone()
                    }
                },
                |model| model.name.clone(),
            ));
        }
        for model in visible {
            if current.is_none_or(|current| !std::ptr::eq(current, model))
                && !choices.contains(&ModelChoice::Identifier(model.identifier.clone()))
            {
                choices.push(ModelChoice::Identifier(model.identifier.clone()));
                labels.push(model.name.clone());
            }
        }
        if self.provider().cloud().is_none() {
            choices.push(ModelChoice::Manual);
            labels.push("Enter model ID…".into());
        }
        let index = choices
            .iter()
            .position(|choice| *choice == selected_choice)
            .or_else(|| {
                choices
                    .iter()
                    .position(|choice| *choice == ModelChoice::Manual)
            })
            .unwrap();
        let manual = choices[index] == ModelChoice::Manual;
        self.choices.replace(choices);
        let labels: Vec<_> = labels.iter().map(String::as_str).collect();
        self.model_row
            .set_model(Some(&gtk::StringList::new(&labels)));
        self.model_row.set_selected(index as u32);
        self.model_row
            .set_sensitive(self.provider().cloud().is_none() || self.provider().id == "elevenlabs");
        self.model_entry.set_text(selected.as_deref().unwrap_or(""));
        self.model_entry.set_visible(manual);
        self.updating.set(false);
        drop(models);
    }
    fn model_changed(&self) {
        if self.updating.get() {
            return;
        }
        let Some(choice) = self
            .choices
            .borrow()
            .get(self.model_row.selected() as usize)
            .cloned()
        else {
            return;
        };
        let manual = choice == ModelChoice::Manual;
        self.model_entry.set_visible(manual);
        if !manual {
            let value = match choice {
                ModelChoice::Default => Value::Null,
                ModelChoice::Identifier(value) => Value::String(value),
                ModelChoice::Manual => unreachable!(),
            };
            self.values
                .borrow_mut()
                .insert(self.provider().model_field.into(), value);
            self.notify_changed();
        } else {
            self.updating.set(true);
            self.model_entry.set_text(
                self.values.borrow()[self.provider().model_field]
                    .as_str()
                    .unwrap_or(""),
            );
            self.updating.set(false);
            self.model_entry.grab_focus();
        }
    }

    pub fn load_models(self: &Rc<Self>) {
        if self.client.borrow().is_some() {
            return;
        }
        let request = CatalogRequest {
            base_url: self.values.borrow()["transcription_base_url"]
                .as_str()
                .unwrap()
                .into(),
            key_env: self.values.borrow()["transcription_api_key_env"]
                .as_str()
                .unwrap()
                .into(),
        };
        let client = proposed_config(&self.config.borrow(), &self.values())
            .ok()
            .and_then(|_| request.client().ok());
        let Some(client) = client else {
            self.status.set_label(
                "Check the model ID, endpoint and key variable name in Connection details.",
            );
            self.status.set_visible(true);
            return;
        };
        let client = Arc::new(client);
        self.client.replace(Some(client.clone()));
        self.refresh_button.set_sensitive(false);
        self.status
            .set_label("Loading models… Your selection will stay unchanged.");
        self.status.set_visible(true);
        let transport = client.clone();
        let task = self.runtime.spawn_background(async move {
            let models = transport.read().await.ok();
            transport.close().await;
            models
        });
        let weak = Rc::downgrade(self);
        self.runtime.spawn(async move {
            let models = task.await.ok().flatten();
            if let Some(owner) = weak.upgrade()
                && owner
                    .client
                    .borrow()
                    .as_ref()
                    .is_some_and(|current| Arc::ptr_eq(current, &client))
            {
                owner.client.borrow_mut().take();
                owner.refresh_button.set_sensitive(true);
                let message = request.message(models.as_deref());
                if let Some(models) = models {
                    owner.models.replace(models);
                    owner.catalog_loaded.set(true);
                    owner.show_models();
                }
                owner.status.set_label(&message);
                owner.status.set_visible(true);
            }
        });
    }
    pub fn stop_lookup(&self) {
        let client = self.client.borrow_mut().take();
        self.refresh_button.set_sensitive(true);
        if let Some(client) = client {
            self.status
                .set_label("Model refresh stopped. Your choice is kept.");
            client.cancel();
        }
    }
    fn accept_config(&self, config: &AppConfig) {
        self.config.replace(config.clone());
    }
}
impl Drop for ProviderSection {
    fn drop(&mut self) {
        self.stop_lookup();
        self.local.stop();
    }
}

pub struct ProviderSettings {
    pub widget: adw::PreferencesPage,
    pub speech: Rc<ProviderSection>,
    timer: RefCell<Option<glib::SourceId>>,
    pending: Cell<bool>,
    pending_credentials: Cell<bool>,
    credentials_changed: Rc<dyn Fn() -> bool>,
    pub status: gtk::Label,
    config: RefCell<AppConfig>,
    save: SaveSettings,
    credentials: Arc<CredentialStore>,
    runtime: Rc<DesktopRuntime>,
    saving_key: Cell<bool>,
}
impl ProviderSettings {
    pub fn new(
        config: &AppConfig,
        data: PathBuf,
        runtime: Rc<DesktopRuntime>,
        credentials: Arc<CredentialStore>,
        save: SaveSettings,
        introduction: Option<&gtk::Widget>,
        credentials_changed: Rc<dyn Fn() -> bool>,
    ) -> Rc<Self> {
        let widget = adw::PreferencesPage::builder()
            .name("providers")
            .title("Providers")
            .icon_name("network-server-symbolic")
            .build();
        if let Some(introduction) = introduction {
            let group = adw::PreferencesGroup::new();
            group.add(introduction);
            widget.add(&group);
        }
        let speech = ProviderSection::new(config, data.clone(), runtime.clone());
        widget.add(&speech.widget);
        let actions = adw::PreferencesGroup::new();
        let status = gtk::Label::builder()
            .xalign(0.0)
            .wrap(true)
            .margin_top(8)
            .build();
        actions.add(&status);
        widget.add(&actions);
        let owner = Rc::new(Self {
            widget,
            speech,
            timer: RefCell::new(None),
            pending: Cell::new(false),
            pending_credentials: Cell::new(false),
            credentials_changed,
            status,
            config: RefCell::new(config.clone()),
            save,
            credentials,
            runtime,
            saving_key: Cell::new(false),
        });
        let weak = Rc::downgrade(&owner);
        owner.speech.on_change(Rc::new(move || {
            if let Some(owner) = weak.upgrade() {
                owner.pending.set(true);
                owner.schedule(350);
            }
        }));
        let focus = gtk::EventControllerFocus::new();
        let weak = Rc::downgrade(&owner);
        focus.connect_leave(move |_| {
            if let Some(owner) = weak.upgrade() {
                owner.apply();
            }
        });
        owner.speech.api_key_entry.add_controller(focus);
        let weak = Rc::downgrade(&owner);
        owner
            .speech
            .api_key_entry
            .connect_entry_activated(move |_| {
                if let Some(owner) = weak.upgrade() {
                    owner.apply();
                }
            });
        owner
    }
    pub fn refresh_config(&self, config: &AppConfig) {
        if self.pending.get() {
            return;
        }
        self.config.replace(config.clone());
        self.speech.refresh_config(config);
        self.status.set_label("");
    }
    fn schedule(self: &Rc<Self>, milliseconds: u64) {
        if let Some(timer) = self.timer.borrow_mut().take() {
            timer.remove();
        }
        let weak = Rc::downgrade(self);
        self.timer.replace(Some(glib::timeout_add_local_once(
            std::time::Duration::from_millis(milliseconds),
            move || {
                if let Some(owner) = weak.upgrade() {
                    owner.timer.borrow_mut().take();
                    owner.apply();
                }
            },
        )));
    }
    pub fn apply(self: &Rc<Self>) {
        if self.saving_key.get()
            || (!self.pending.get()
                && !self.pending_credentials.get()
                && self.speech.api_key_entry.text().trim().is_empty())
        {
            return;
        }
        if !self.speech.is_ready() {
            self.status
                .set_label("This choice will save when the selected model finishes downloading.");
            return;
        }
        {
            let section = &self.speech;
            let values = section.values();
            let model = values[section.provider().model_field].as_str();
            if model.is_some_and(|model| !valid_identifier(model))
                || (section.provider().id == "litellm" && model.is_none_or(str::is_empty))
            {
                self.status.set_label(&format!(
                    "Choose a {} model or enter its deployment ID.",
                    "speech"
                ));
                return;
            }
        }
        if self.speech.provider().id == "microsoft"
            && self.speech.values()["microsoft_region"]
                .as_str()
                .is_some_and(|region| !region.is_empty() && !valid_azure_region(region))
        {
            self.status.set_label(
                "Enter the region name from your Azure Speech resource, for example swedencentral.",
            );
            return;
        }
        let baseline = serde_json::to_value(&*self.config.borrow()).expect("serializable config");
        let changes = self
            .speech
            .values()
            .into_iter()
            .filter(|(key, value)| baseline[key] != *value)
            .collect();
        let Ok(config) = proposed_config(&self.config.borrow(), &changes) else {
            self.status.set_label(
                "Check Connection details. Use a plain base URL and an environment variable name.",
            );
            return;
        };
        let key = text::trim(&self.speech.api_key_entry.text()).to_owned();
        if let Some(cloud) = self.speech.provider().cloud()
            && !key.is_empty()
        {
            self.speech.api_key_entry.set_text("");
            self.saving_key.set(true);
            self.widget.set_sensitive(false);
            self.status.set_label("Saving your key…");
            let credentials = self.credentials.clone();
            let weak = Rc::downgrade(self);
            self.runtime.spawn(async move {
                let error = credentials
                    .store_key(cloud, &key)
                    .await
                    .err()
                    .map(|error| error.to_string());
                if let Some(owner) = weak.upgrade() {
                    owner.saving_key.set(false);
                    owner.widget.set_sensitive(true);
                    if let Some(error) = error {
                        owner.status.set_label(&error);
                    } else {
                        owner.pending_credentials.set(true);
                        owner.apply();
                    }
                }
            });
            return;
        }
        if (self.save)(&changes) {
            if self.pending_credentials.get() {
                if !(self.credentials_changed)() {
                    self.schedule(1000);
                    return;
                }
                self.pending_credentials.set(false);
            }
            self.pending.set(false);
            self.config.replace(config.clone());
            self.speech.accept_config(&config);
            self.status
                .set_label("Saved automatically. Applies to the next recording.");
        } else {
            self.status
                .set_label("Waiting for active work to finish before saving. Your edits are kept.");
            self.pending.set(true);
            self.schedule(1000);
        }
    }
}

/// The short benchmark behind the suggestion, plain and in one expander.
fn why_providers() -> adw::ExpanderRow {
    let why = adw::ExpanderRow::builder()
        .title("Why these providers")
        .subtitle("A 62-clip benchmark of Czech and English speech, word error rates in %")
        .subtitle_lines(0)
        .build();
    for line in WHY_LINES {
        let label = gtk::Label::builder()
            .label(line)
            .xalign(0.0)
            .wrap(true)
            .margin_top(6)
            .margin_bottom(6)
            .margin_start(12)
            .margin_end(12)
            .build();
        why.add_row(&label);
    }
    let table = gtk::Grid::builder()
        .column_spacing(14)
        .row_spacing(4)
        .margin_top(6)
        .margin_bottom(6)
        .margin_start(12)
        .margin_end(12)
        .build();
    for (column, heading) in BENCHMARK_HEADER.iter().enumerate() {
        let label = gtk::Label::builder()
            .label(*heading)
            .xalign(if column == 0 { 0.0 } else { 1.0 })
            .build();
        label.add_css_class("caption-heading");
        table.attach(&label, column as i32, 0, 1, 1);
    }
    for (row, values) in BENCHMARK_ROWS.iter().enumerate() {
        for (column, value) in values.iter().enumerate() {
            let label = gtk::Label::builder()
                .label(*value)
                .xalign(if column == 0 { 0.0 } else { 1.0 })
                .build();
            label.add_css_class("caption");
            if column > 0 {
                label.add_css_class("numeric");
            }
            table.attach(&label, column as i32, row as i32 + 1, 1, 1);
        }
    }
    let scroller = gtk::ScrolledWindow::builder()
        .hscrollbar_policy(gtk::PolicyType::Automatic)
        .vscrollbar_policy(gtk::PolicyType::Never)
        .propagate_natural_height(true)
        .child(&table)
        .build();
    why.add_row(&scroller);
    let note = gtk::Label::builder()
        .label(WHY_NOTE)
        .xalign(0.0)
        .wrap(true)
        .margin_top(6)
        .margin_bottom(6)
        .margin_start(12)
        .margin_end(12)
        .build();
    note.add_css_class("caption");
    why.add_row(&note);
    why
}

/// A caption in its own list row, so hints stay beside the control they explain.
fn note_row(label: &gtk::Label) -> gtk::ListBoxRow {
    note_row_for(label)
}
fn note_row_for(child: &impl IsA<gtk::Widget>) -> gtk::ListBoxRow {
    gtk::ListBoxRow::builder()
        .activatable(false)
        .selectable(false)
        .child(child)
        .build()
}
/// Show or hide a caption together with the row that holds it.
fn show_note(label: &gtk::Label, visible: bool) {
    label.set_visible(visible);
    if let Some(row) = label.parent() {
        row.set_visible(visible);
    }
}
