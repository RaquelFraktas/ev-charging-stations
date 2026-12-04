# 2024 U.S. Mercedes-Benz EQB 300 4MATIC assumptions. Everything the user can
# change in the UI arrives as a plan input; these are only defaults.
module VehicleProfile
  NAME = "2024 Mercedes-Benz EQB 300 4MATIC (U.S.)".freeze
  EPA_RANGE_MILES = 205 # EPA full-battery reference
  DEFAULT_WORKING_RANGE_MILES = 175 # editable highway estimate (~85% of EPA for 70+ mph / cool weather)
  MAX_DC_KW = 100 # vehicle DC charging cap
  DEFAULT_RESERVE_PCT = 20
  DEFAULT_BACKUP_FLOOR_PCT = 20
  DEFAULT_BATTERY_PCT = 80
  DC_CONNECTOR = "CCS1".freeze
  AC_CONNECTOR = "J1772".freeze

  def self.as_json
    {
      name: NAME,
      epa_range_miles: EPA_RANGE_MILES,
      default_working_range_miles: DEFAULT_WORKING_RANGE_MILES,
      max_dc_kw: MAX_DC_KW,
      default_reserve_pct: DEFAULT_RESERVE_PCT,
      default_backup_floor_pct: DEFAULT_BACKUP_FLOOR_PCT,
      default_battery_pct: DEFAULT_BATTERY_PCT,
      dc_connector: DC_CONNECTOR,
      ac_connector: AC_CONNECTOR
    }
  end
end
