package Dwarf::Config::Env;
use Dwarf::Pragma;
use parent 'Dwarf::Config';
use Scalar::Util qw/blessed reftype/;
use Dwarf::Config::Dotenv;
use Dwarf::Config::Secret;

sub secret {
	my ($self, $name) = @_;
	return Dwarf::Config::Secret->new($name);
}

sub env_prefix { '' }

sub env_name_for {
	my ($class, $path) = @_;
	return $class->env_prefix . uc($path =~ s{/}{_}gr);
}

sub env_file {
	my $self = shift;
	return unless $self->c;
	return $self->c->base_dir . '/../.env';
}

sub init {
	my $self = shift;
	Dwarf::Config::Dotenv->load($self->env_file);
	$self->SUPER::init;
	$self->apply_secrets;
}

sub secret_entries {
	my ($class, %args) = @_;
	my $self = bless { %args }, $class;
	$self->set($self->setup);
	return [ $self->walk_secrets ];
}

sub walk_secrets {
	my $self = shift;
	my @entries;
	$self->_walk($self, [], \@entries);
	return sort { $a->{seq} <=> $b->{seq} } @entries;
}

sub _walk {
	my ($self, $node, $path, $entries) = @_;

	if (reftype($node) eq 'HASH') {
		for my $key (keys %$node) {
			next if !@$path && ($key eq 'context' || $key =~ /^_/ || $key =~ /^is_data_/);
			$self->_visit(\$node->{$key}, [@$path, $key], $entries);
		}
	} elsif (reftype($node) eq 'ARRAY') {
		for my $i (0 .. $#$node) {
			$self->_visit(\$node->[$i], [@$path, $i], $entries);
		}
	}
}

sub _visit {
	my ($self, $ref, $path, $entries) = @_;
	my $value = $$ref;

	if (blessed $value) {
		return unless $value->isa('Dwarf::Config::Secret');
		my $joined = join '/', @$path;
		push @$entries, {
			path => $joined,
			env  => $value->name // $self->env_name_for($joined),
			ref  => $ref,
			seq  => $value->seq,
		};
		return;
	}

	$self->_walk($value, $path, $entries) if ref $value;
}

sub apply_secrets {
	my $self = shift;
	${ $_->{ref} } = $ENV{ $_->{env} } for $self->walk_secrets;
}

1;
