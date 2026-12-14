// Firefox-Zia: load the AutoConfig file installed next to firefox.exe in the
// dedicated Firefox-Zia copy only (never in the system Firefox installation).
// The customization needs browser-chrome access, so the AutoConfig sandbox is
// disabled for this copy. See SECURITY.md ("Residual risks").
pref("general.config.filename", "firefox-zia.cfg");
pref("general.config.obscure_value", 0);
pref("general.config.sandbox_enabled", false);
