# frozen_string_literal: true

require 'active_support/concern'
require 'poly/version'
require 'poly/polymorphic_join_error'
require 'poly/joins'
require 'poly/role'
require 'poly/owners'
require 'poly/stack'
require 'poly/migration'

# Structural identity substrate for Rails polymorphic `belongs_to` associations.
#
# Poly adds type-safe joins (`Poly::Joins`), role columns (`Poly::Role`),
# write-time owner stamping (`Poly::Owners`), a role-discriminated history
# primitive (`Poly::Stack`) and schema helpers (`Poly::Migration`). It does not
# implement tenancy, policy or business logic.
module Poly
end
