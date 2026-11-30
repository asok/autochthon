# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Library source files' do
  lib_root = File.expand_path('../../lib', __dir__)
  files = Dir.glob("#{lib_root}/**/*.{rb,rake}")

  it 'exist' do
    expect(files).not_to be_empty
  end

  files.each do |path|
    it "#{path.delete_prefix("#{lib_root}/")} declares frozen string literals" do
      expect(File.foreach(path).first).to eq("# frozen_string_literal: true\n")
    end
  end
end
