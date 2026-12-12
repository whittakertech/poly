# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Poly::Role do
  describe 'validations' do
    it 'is valid with a conforming role' do
      tagging = build(:tagging, taggable_role: 'primary')

      expect(tagging).to be_valid
    end

    it 'is invalid without a role' do
      tagging = build(:tagging, taggable_role: nil)

      expect(tagging).not_to be_valid
      expect(tagging.errors[:taggable_role]).to include("can't be blank")
    end

    it 'accepts uppercase characters after normalization downcases them' do
      tagging = build(:tagging, taggable_role: 'Primary')

      expect(tagging).to be_valid
      expect(tagging.taggable_role).to eq('primary')
    end

    it 'is invalid with spaces' do
      tagging = build(:tagging, taggable_role: 'my role')

      expect(tagging).not_to be_valid
      expect(tagging.errors[:taggable_role]).to include('is invalid')
    end

    it 'is invalid with special characters' do
      tagging = build(:tagging, taggable_role: 'role-name')

      expect(tagging).not_to be_valid
    end

    it 'allows underscores and digits' do
      tagging = build(:tagging, taggable_role: 'role_123')

      expect(tagging).to be_valid
    end

    it 'is invalid when exceeding max length' do
      tagging = build(:tagging, taggable_role: 'a' * 65)

      expect(tagging).not_to be_valid
      expect(tagging.errors[:taggable_role]).to include(/too long/)
    end

    it 'allows roles up to max length' do
      tagging = build(:tagging, taggable_role: 'a' * 64)

      expect(tagging).to be_valid
    end
  end

  describe 'normalization' do
    it 'strips whitespace before validation' do
      tagging = build(:tagging, taggable_role: '  primary  ')
      tagging.valid?

      expect(tagging.taggable_role).to eq('primary')
    end

    it 'downcases before validation' do
      tagging = build(:tagging, taggable_role: 'PRIMARY')
      tagging.valid?

      expect(tagging.taggable_role).to eq('primary')
    end

    it 'strips and downcases combined' do
      tagging = build(:tagging, taggable_role: '  My_Role  ')
      tagging.valid?

      expect(tagging.taggable_role).to eq('my_role')
    end
  end

  describe '.for_role' do
    it 'scopes records by role' do
      primary = create(:tagging, taggable_role: 'primary')
      create(:tagging, taggable_role: 'secondary')

      results = Tagging.for_role('primary')

      expect(results).to contain_exactly(primary)
    end

    it 'returns empty relation when no matches' do
      create(:tagging, taggable_role: 'primary')

      results = Tagging.for_role('nonexistent')

      expect(results).to be_empty
    end

    it 'normalizes the input role before querying' do
      tagging = create(:tagging, taggable_role: 'primary')

      expect(Tagging.for_role('  PRIMARY  ')).to contain_exactly(tagging)
    end
  end

  describe 'for_<assoc>_role' do
    it 'is defined for a single-association model and matches for_role' do
      tagging = create(:tagging, taggable_role: 'primary')

      expect(Tagging.for_taggable_role('  PRIMARY ')).to contain_exactly(tagging)
      expect(Tagging.for_taggable_role('  PRIMARY ').to_sql).to eq(Tagging.for_role('  PRIMARY ').to_sql)
    end
  end

  describe 'multiple poly_role declarations on one model' do
    let(:pairing_class) do
      Class.new(ApplicationRecord) do
        self.table_name = 'pairings'
        belongs_to :left, polymorphic: true
        belongs_to :right, polymorphic: true
        include Poly::Role

        def self.name = 'Pairing'
      end
    end

    before do
      stub_const('Pairing', pairing_class)
      allow(pairing_class).to receive(:warn)
      pairing_class.poly_role :left
      pairing_class.poly_role :right
    end

    it 'warns naming the per-association scope on the second declaration' do
      other = Class.new(pairing_class.superclass) do
        self.table_name = 'pairings'
        belongs_to :left, polymorphic: true
        belongs_to :right, polymorphic: true
        include Poly::Role

        poly_role :left
      end

      expect { other.poly_role :right }.to output(/for_right_role/).to_stderr
    end

    it 'scopes each association to its own column' do
      post = create(:post)
      a = pairing_class.create!(left: post, left_role: 'x', right: post, right_role: 'y')
      b = pairing_class.create!(left: post, left_role: 'y', right: post, right_role: 'x')

      expect(pairing_class.for_left_role('x')).to contain_exactly(a)
      expect(pairing_class.for_right_role('x')).to contain_exactly(b)
    end

    it 'keeps for_role bound to the first declaration' do
      post = create(:post)
      a = pairing_class.create!(left: post, left_role: 'x', right: post, right_role: 'y')
      pairing_class.create!(left: post, left_role: 'y', right: post, right_role: 'x')

      expect(pairing_class.for_role('x')).to contain_exactly(a)
    end

    it 'does not warn when the same association is redeclared' do
      expect { pairing_class.poly_role :left }.not_to output.to_stderr
    end
  end

  describe 'immutability' do
    it 'prevents role changes on update when immutable: true' do
      stub_const('ImmutableTagging', Class.new(ApplicationRecord) do
        self.table_name = 'taggings'
        belongs_to :taggable, polymorphic: true
        include Poly::Role

        poly_role :taggable, immutable: true
      end)
      tagging = ImmutableTagging.create!(taggable: create(:post), taggable_role: 'primary')
      tagging.taggable_role = 'secondary'
      expect(tagging).not_to be_valid
    end
  end

  describe 'the if: option' do
    let(:model) do
      Class.new(ApplicationRecord) do
        self.table_name = 'optional_taggings'
        belongs_to :taggable, polymorphic: true, optional: true
        include Poly::Role

        poly_role :taggable, if: -> { taggable_type.present? }
      end
    end

    before { stub_const('OptionalTagging', model) }

    context 'when the condition holds' do
      it 'requires a role' do
        record = OptionalTagging.new(taggable: create(:post))

        expect(record).not_to be_valid
        expect(record.errors[:taggable_role]).to include("can't be blank")
      end

      it 'rejects a malformed role' do
        record = OptionalTagging.new(taggable: create(:post), taggable_role: 'role-name')

        expect(record).not_to be_valid
        expect(record.errors[:taggable_role]).to include('is invalid')
      end

      it 'rejects an over-long role' do
        record = OptionalTagging.new(taggable: create(:post), taggable_role: 'a' * 65)

        expect(record).not_to be_valid
        expect(record.errors[:taggable_role]).to include(/too long/)
      end

      it 'accepts a conforming role' do
        expect(OptionalTagging.new(taggable: create(:post), taggable_role: 'primary')).to be_valid
      end
    end

    context 'when the condition does not hold' do
      it 'does not require a role' do
        expect(OptionalTagging.new).to be_valid
      end

      it 'skips the format and length validations' do
        expect(OptionalTagging.new(taggable_role: 'role-name')).to be_valid
        expect(OptionalTagging.new(taggable_role: 'a' * 65)).to be_valid
      end

      it 'still normalizes the role' do
        record = OptionalTagging.new(taggable_role: '  Primary  ')
        record.valid?

        expect(record.taggable_role).to eq('primary')
      end

      it 'normalizes a blank role to nil' do
        record = OptionalTagging.new(taggable_role: '   ')
        record.valid?

        expect(record.taggable_role).to be_nil
      end
    end

    it 'leaves for_role unchanged' do
      tagged = OptionalTagging.create!(taggable: create(:post), taggable_role: 'primary')
      OptionalTagging.create!

      expect(OptionalTagging.for_role('  PRIMARY ')).to contain_exactly(tagged)
    end

    it 'keeps immutable: enforced when combined with if:' do
      stub_const('OptionalImmutableTagging', Class.new(ApplicationRecord) do
        self.table_name = 'optional_taggings'
        belongs_to :taggable, polymorphic: true, optional: true
        include Poly::Role

        poly_role :taggable, immutable: true, if: -> { taggable_type.present? }
      end)
      record = OptionalImmutableTagging.create!(taggable: create(:post), taggable_role: 'primary')
      record.taggable_role = 'secondary'

      expect(record).not_to be_valid
      expect(record.errors[:taggable_role]).to include('cannot be changed once set')
    end

    it 'accepts a method name as the condition' do
      klass = Class.new(ApplicationRecord) do
        self.table_name = 'optional_taggings'
        belongs_to :taggable, polymorphic: true, optional: true
        include Poly::Role

        poly_role :taggable, if: :tagged?

        def tagged? = taggable_type.present?
      end
      stub_const('SymbolTagging', klass)

      expect(SymbolTagging.new).to be_valid
      expect(SymbolTagging.new(taggable: create(:post))).not_to be_valid
    end

    it 'rejects unknown options' do
      expect do
        Class.new(ApplicationRecord) do
          self.table_name = 'optional_taggings'
          include Poly::Role

          poly_role :taggable, unless: :x
        end
      end.to raise_error(ArgumentError, /unknown keyword: :unless/)
    end
  end

  describe 'without if:' do
    it 'validates every record, exactly as in 1.3' do
      stub_const('PlainTagging', Class.new(ApplicationRecord) do
        self.table_name = 'optional_taggings'
        belongs_to :taggable, polymorphic: true, optional: true
        include Poly::Role

        poly_role :taggable
      end)

      record = PlainTagging.new

      expect(record).not_to be_valid
      expect(record.errors[:taggable_role]).to include("can't be blank")
      expect(PlainTagging.new(taggable_role: 'primary')).to be_valid
    end
  end
end
