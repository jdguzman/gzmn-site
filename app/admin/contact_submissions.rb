ActiveAdmin.register ContactSubmission do
  menu label: "Enquiries", priority: 1
  actions :index, :show
  config.batch_actions = false
  config.sort_order = "created_at_desc"

  filter :name
  filter :email
  filter :company
  filter :created_at

  index download_links: false do
    column("Received", :created_at)
    column :name
    column :email
    column :company
    actions defaults: false do |submission|
      item "View", admin_contact_submission_path(submission)
    end
  end

  show title: ->(submission) { "Enquiry from #{submission.name}" } do
    attributes_table do
      row("Received") { resource.created_at }
      row :name
      row :email
      row :company
      row(:message) { pre resource.message, style: "white-space: pre-wrap; overflow-wrap: anywhere; font: inherit;" }
    end
  end
end
