class CreateContactSubmissions < ActiveRecord::Migration[8.1]
  def change
    create_table :contact_submissions do |t|
      t.string :name, null: false, limit: 120
      t.string :email, null: false, limit: 254
      t.string :company, limit: 160
      t.text :message, null: false
      t.string :submission_token, null: false
      t.timestamps
    end
    add_index :contact_submissions, :created_at
    add_index :contact_submissions, :submission_token, unique: true
  end
end
