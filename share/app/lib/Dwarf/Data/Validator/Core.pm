package Dwarf::Data::Validator::Core;
use parent 'Data::Validator';
use Mouse;

has extra_args => (
	is         => 'rw',
	isa        => 'ArrayRef',
	auto_deref => 1,
	lazy       => 1,
	default    => sub { [] },
	required   => 0,
);

has errors => (
	is        => 'rw',
	isa       => 'ArrayRef',

	required  => 0,

	predicate => 'has_errors',
	clearer   => 'clear_errors',
);

around unknown_parameters => sub {
	my($next, $self, $rules, $args) = @_;
	@{ $self->extra_args } = $self->$next($rules, $args);
	return;
};

around validate => sub {
	my($next, $self, @args) = @_;
	my $args = $self->$next(@args);
	&Internals::SvREADONLY($args, 0);
	return $args;
};

around validate => sub {
	my($next, $self, @args) = @_;
	my @retvals = $self->$next(@args);
	push @retvals, $self->extra_args;
	@{$self->extra_args} = ();
	return @retvals;
};

around unknown_parameters => sub {
	my($next, $self, $rules, $args) = @_;
	my %unknowns = $self->$next($rules, $args);
	while(my($k, $v) = each %unknowns) {
		$args->{$k} = $v;
	}
	return %unknowns;
};

around found_errors => sub {
	my($next, $self, $args, @errors) = @_;
	$self->errors(\@errors);
	return $args;
};

no Mouse;

1;