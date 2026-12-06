require "io/console"

namespace :admin do
  def admin_password
    return ENV["ADMIN_PASSWORD"] if ENV["ADMIN_PASSWORD"].present?
    abort "Set ADMIN_PASSWORD or run this task with an interactive terminal." unless $stdin.tty?
    print "Password (at least 14 characters): "
    password = $stdin.noecho(&:gets).to_s.chomp
    puts
    print "Confirm password: "
    confirmation = $stdin.noecho(&:gets).to_s.chomp
    puts
    abort "Passwords did not match." unless password == confirmation
    password
  end

  desc "Create an admin using EMAIL and a hidden password prompt (or ADMIN_PASSWORD)"
  task create: :environment do
    email = ENV.fetch("EMAIL").strip.downcase
    abort "An admin with this email already exists. Use admin:reset_password to change its password." if AdminUser.exists?(email: email)
    password = admin_password
    AdminUser.transaction do
      AdminUser.create!(email: email, password: password, password_confirmation: password, owner: !AdminUser.exists?)
    end
    puts "Admin created: #{email}"
  end

  desc "Reset an existing admin password using EMAIL and a hidden prompt (or ADMIN_PASSWORD)"
  task reset_password: :environment do
    admin = AdminUser.find_by!(email: ENV.fetch("EMAIL").strip.downcase)
    password = admin_password
    admin.update!(password: password, password_confirmation: password)
    puts "Admin password updated."
  end
end
