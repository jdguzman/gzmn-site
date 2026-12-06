require "test_helper"

class ContactSubmissionTest < ActiveSupport::TestCase
  test "normalizes fields and accepts a well-formed enquiry" do
    submission = ContactSubmission.new(
      name: "  Ada Lovelace  ",
      email: " ADA@EXAMPLE.COM ",
      company: "  Analytical Engines  ",
      message: "  I would like to talk.  ",
      submission_token: "nonce-1"
    )

    assert_predicate submission, :valid?
    assert_equal "Ada Lovelace", submission.name
    assert_equal "ada@example.com", submission.email
    assert_equal "Analytical Engines", submission.company
    assert_equal "I would like to talk.", submission.message
  end

  test "rejects blank or malformed required contact details" do
    submission = ContactSubmission.new(
      name: "",
      email: "not-an-email",
      message: "",
      submission_token: "nonce-2"
    )

    assert_not_predicate submission, :valid?
    assert_includes submission.errors[:name], "can't be blank"
    assert_includes submission.errors[:email], "is invalid"
    assert_includes submission.errors[:message], "can't be blank"
  end

  test "enforces the public form length limits" do
    submission = ContactSubmission.new(
      name: "n" * 121,
      email: "e" * 244 + "@example.com",
      company: "c" * 161,
      message: "m" * 5001,
      submission_token: "nonce-3"
    )

    assert_not_predicate submission, :valid?
    assert_includes submission.errors[:name], "is too long (maximum is 120 characters)"
    assert_includes submission.errors[:email], "is too long (maximum is 254 characters)"
    assert_includes submission.errors[:company], "is too long (maximum is 160 characters)"
    assert_includes submission.errors[:message], "is too long (maximum is 5000 characters)"
  end
end
