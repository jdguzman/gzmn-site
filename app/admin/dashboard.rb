ActiveAdmin.register_page "Dashboard" do
  menu priority: 0
  content title: "Enquiries" do
    para "Contact form submissions are stored here for your review."
    para link_to("View enquiries", admin_contact_submissions_path)
    panel "Latest enquiries" do
      table_for ContactSubmission.order(created_at: :desc).limit(10) do
        column("Received", :created_at)
        column :name
        column :email
        column("View") { |submission| link_to "Open enquiry", admin_contact_submission_path(submission) }
      end
    end
  end
end
