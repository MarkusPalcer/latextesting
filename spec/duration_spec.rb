# frozen_string_literal: true

RSpec.describe LatexTesting::Duration do
  describe ".to_seconds" do
    it "treats an Integer as seconds" do
      expect(described_class.to_seconds(42)).to eq(42)
      expect(described_class.to_seconds(0)).to eq(0)
      expect(described_class.to_seconds(3600)).to eq(3600)
    end

    it "parses a plain number string as seconds" do
      expect(described_class.to_seconds("42")).to eq(42)
      expect(described_class.to_seconds("0")).to eq(0)
    end

    it "parses seconds with unit suffix" do
      expect(described_class.to_seconds("30s")).to eq(30)
      expect(described_class.to_seconds("1s")).to eq(1)
    end

    it "parses minutes with unit suffix" do
      expect(described_class.to_seconds("5m")).to eq(300)
      expect(described_class.to_seconds("1m")).to eq(60)
    end

    it "parses hours with unit suffix" do
      expect(described_class.to_seconds("1h")).to eq(3600)
      expect(described_class.to_seconds("2h")).to eq(7200)
    end

    it "parses compound durations" do
      expect(described_class.to_seconds("1m30s")).to eq(90)
      expect(described_class.to_seconds("1h30m")).to eq(5400)
      expect(described_class.to_seconds("1h30m45s")).to eq(5445)
      expect(described_class.to_seconds("2h 15m")).to eq(8100)
    end

    it "returns the default timeout for nil" do
      expect(described_class.to_seconds(nil)).to eq(120)
    end

    it "raises for invalid types" do
      expect { described_class.to_seconds(Object.new) }
        .to raise_error(ArgumentError, /build_timeout must be an Integer/)
    end

    it "raises for invalid duration strings" do
      expect { described_class.to_seconds("abc") }
        .to raise_error(ArgumentError, /Invalid duration string/)
      expect { described_class.to_seconds("30x") }
        .to raise_error(ArgumentError, /Invalid duration string/)
      expect { described_class.to_seconds("") }
        .to raise_error(ArgumentError, /Invalid duration string/)
    end

    it "handles whitespace in duration strings" do
      expect(described_class.to_seconds(" 5m ")).to eq(300)
      expect(described_class.to_seconds("1 m 30 s")).to eq(90)
    end
  end
end
