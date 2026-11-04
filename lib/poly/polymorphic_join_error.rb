# frozen_string_literal: true

# Raised by the generated `joins_<association>` methods when a join cannot be
# built safely: the argument is not an ActiveRecord model, or the target model
# does not declare the inverse `has_many`/`has_one ..., as:` association.
class Poly::PolymorphicJoinError < StandardError; end

# Deprecated: use Poly::PolymorphicJoinError. Kept as an alias so existing
# `rescue PolymorphicJoinError` / `is_a?(PolymorphicJoinError)` callers keep
# working across the 1.2.0 rename.
PolymorphicJoinError = Poly::PolymorphicJoinError
