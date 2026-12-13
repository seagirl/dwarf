package Dwarf::Config::Export;
use Dwarf::Pragma;
use Dwarf::Util qw/load_class/;
use Scalar::Util qw/reftype/;

sub entries {
	my ($class, $key_class, $c) = @_;
	load_class($key_class) unless $key_class->can('setup');
	die "$key_class は Dwarf::Config::Env を継承していません\n" unless $key_class->isa('Dwarf::Config::Env');
	return $key_class->secret_entries(context => $c);
}

sub lines {
	my ($class, $entries, $config) = @_;
	return map { sprintf "%s=%s", $_->{env}, $class->quote($class->value($config, $_->{path})) } @$entries;
}

sub value {
	my ($class, $config, $path) = @_;
	my $node = $config;
	for my $seg (split m{/}, $path) {
		return undef unless ref $node;
		if (reftype($node) eq 'ARRAY') {
			return undef unless $seg =~ /^\d+$/;
			$node = $node->[$seg];
		} else {
			$node = $node->{$seg};
		}
	}
	return $node;
}

sub template_lines {
	my ($class, $entries) = @_;
	return map { ("# $_->{path}", "$_->{env}=") } @$entries;
}

sub quote {
	my ($class, $value) = @_;
	return '' unless defined $value && $value ne '';
	return $value unless $value =~ /[\s#'"]/;
	return qq{"$value"} unless $value =~ /"/;
	return qq{'$value'};
}

1;
