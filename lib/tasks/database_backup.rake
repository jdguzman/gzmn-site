require "sqlite3"

namespace :db do
  desc "Create a consistent SQLite snapshot at BACKUP_PATH; copy it off the server afterward"
  task backup: :environment do
    destination_path = File.expand_path(ENV.fetch("BACKUP_PATH"))
    source_path = File.expand_path(ActiveRecord::Base.connection_db_config.database)
    abort "Backup destination must differ from the live database." if destination_path == source_path
    abort "Backup destination already exists; choose a new filename." if File.exist?(destination_path)
    FileUtils.mkdir_p(File.dirname(destination_path))
    old_umask = File.umask(0o077)
    source = SQLite3::Database.new(source_path, readonly: true)
    destination = SQLite3::Database.new(destination_path)
    backup = SQLite3::Backup.new(destination, "main", source, "main")
    result = backup.step(-1)
    raise "SQLite backup did not complete (result #{result})." unless result == SQLite3::Constants::ErrorCode::DONE
    backup.finish
    backup = nil
    raise "Backup integrity check failed." unless destination.get_first_value("PRAGMA integrity_check") == "ok"
    puts "Consistent backup created at #{destination_path}. Copy it to your off-cluster backup storage."
  ensure
    backup&.finish
    destination&.close
    source&.close
    File.umask(old_umask) if old_umask
  end
end
