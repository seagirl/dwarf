package Dwarf::Config::Dotenv;
use Dwarf::Pragma;
use Encode qw/encode_utf8/;

sub load {
	my ($class, $path) = @_;
	return [] unless defined $path && -f $path;

	open my $fh, '<:encoding(UTF-8)', $path or die "cannot open $path: $!";
	my @loaded;
	my $lineno = 0;

	while (my $line = <$fh>) {
		$lineno++;
		chomp $line;
		$line =~ s/^\s+|\s+$//g;
		next if $line eq '' || $line =~ /^#/;

		$line =~ s/^export\s+//;

		unless ($line =~ /^([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$/) {
			warn encode_utf8("[dotenv] $path:$lineno: 不正な行を無視しました\n");
			next;
		}
		my ($key, $value) = ($1, $2);

		if ($value =~ /^"(.*)"$/ || $value =~ /^'(.*)'$/) {
			$value = $1;
		}

		next if defined $ENV{$key};
		$ENV{$key} = $value;
		push @loaded, $key;
	}

	close $fh;
	return \@loaded;
}

1;
