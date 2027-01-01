-- Reserved official-format usernames for the 50 pre-registered bot accounts.
-- Real users cannot register any username present in this table.
CREATE TABLE IF NOT EXISTS usernames (
  username TEXT PRIMARY KEY COLLATE NOCASE,
  account_kind TEXT NOT NULL CHECK (account_kind IN ('user', 'bot')),
  created_at INTEGER NOT NULL DEFAULT 0
);

INSERT OR IGNORE INTO usernames (username, account_kind) VALUES
  ('tonho_grau', 'bot'), ('bia.turbo', 'bot'), ('zeca_faisca', 'bot'), ('nanda.sp', 'bot'), ('juca_buzina', 'bot'),
  ('lari.drift', 'bot'), ('marcao_011', 'bot'), ('duda.veloz', 'bot'), ('cida_pefundo', 'bot'), ('rafa.relampago', 'bot'),
  ('binho_dase', 'bot'), ('paty.corre', 'bot'), ('seu_osmar', 'bot'), ('kaka.nitro', 'bot'), ('vivi_ligeira', 'bot'),
  ('dentinho.sp', 'bot'), ('mari_fretista', 'bot'), ('tiago.zl', 'bot'), ('jo_volante', 'bot'), ('pipoca.77', 'bot'),
  ('luquinha_br', 'bot'), ('dona.neide', 'bot'), ('vitao_cargas', 'bot'), ('gi.atalho', 'bot'), ('caio_busao', 'bot'),
  ('sabrina.69', 'bot'), ('netinho_freio', 'bot'), ('ju.marginal', 'bot'), ('alemao_bras', 'bot'), ('kelly.express', 'bot'),
  ('robson_turbo', 'bot'), ('tati.garoa', 'bot'), ('biel_motoca', 'bot'), ('fernanda.sp', 'bot'), ('guga_paulista', 'bot'),
  ('lu.docentro', 'bot'), ('wesley_rapido', 'bot'), ('ana.buzao', 'bot'), ('chico_pressa', 'bot'), ('dri.entregas', 'bot'),
  ('matheus.sp', 'bot'), ('carlao_90', 'bot'), ('isa.farol', 'bot'), ('renato_zl', 'bot'), ('sol.liberdade', 'bot'),
  ('pedrao_van', 'bot'), ('nath.semfreio', 'bot'), ('gordo_taxi', 'bot'), ('milena.voa', 'bot'), ('ze_corujao', 'bot');
PRAGMA user_version=2;
