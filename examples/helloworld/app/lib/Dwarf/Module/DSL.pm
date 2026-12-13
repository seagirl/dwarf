package Dwarf::Module::DSL;
use Dwarf::Pragma;
use Dwarf::Data::Validator;
use Dwarf::SQLBuilder;
use Dwarf::Util qw/load_class dwarf_log/;
use Carp qw/croak/;
use Scalar::Util qw/weaken/;

use Dwarf::Accessor {
	ro => [qw/context module/],
	rw => [qw/model_prefix repository_prefix qbuilder_prefix usecase_prefix presenter_prefix/]
};

our @FUNC = qw/
	self app c model m repository qbuilder usecase presenter
	conf db error e env log log_info log_error debug
	session param parameters
	request req method
	response res status type header headers body
	not_found unauthorized finish redirect
	is_cli is_production
	load_plugin load_plugins
	render dump new_query new_named_query args ret
/;

sub new {
	my $class = shift;
	my $self = bless { @_ }, $class;
	dwarf_log 'new DSL';
	return $self;
}

sub DESTROY {
	my $self = shift;
	dwarf_log 'DESTROY DSL';
}

sub init {}

sub _build_model_prefix       { $_[0]->{model_prefix} ||= $_[0]->c->namespace . '::Model' }
sub _build_repository_prefix  { $_[0]->{repository_prefix} ||= $_[0]->c->namespace . '::Repository' }
sub _build_qbuilder_prefix    { $_[0]->{qbuilder_prefix} ||= $_[0]->c->namespace . '::QueryBuilder' }
sub _build_usecase_prefix     { $_[0]->{usecase_prefix} ||= $_[0]->c->namespace . '::Usecase' }
sub _build_presenter_prefix   { $_[0]->{presenter_prefix} ||= $_[0]->c->namespace . '::Presenter' }

sub app             { shift->context }
sub c               { shift->context }
sub m               { shift->model(@_) }
sub conf            { shift->c->conf(@_) }
sub db              { shift->c->db(@_) }
sub error           { shift->c->error(@_) }
sub e               { shift->c->error(@_) }
sub env             { shift->c->env }
sub log             { shift->c->log(@_) }
sub log_info        { shift->c->log_info(@_) }
sub log_error       { shift->c->log_error(@_) }
sub debug           { shift->c->debug(@_) }

sub session         { shift->c->session(@_) }
sub param           { shift->c->request->param(@_) }
sub parameters      { shift->c->request->parameters(@_) }
sub request         { shift->c->request(@_) }
sub req             { shift->c->request(@_) }
sub method          { shift->c->method(@_) }
sub response        { shift->c->response(@_) }
sub res             { shift->c->response(@_) }
sub status          { shift->c->status(@_) }
sub type            { shift->c->type(@_) }
sub header          { shift->c->header(@_) }
sub headers         { shift->c->headers(@_) }
sub body            { shift->c->body(@_) }

sub not_found       { shift->c->not_found(@_) }
sub unauthorized    { shift->c->unauthorized(@_) }
sub finish          { shift->c->finish(@_) }
sub redirect        { shift->c->redirect(@_) }
sub is_cli          { shift->c->is_cli(@_) }
sub is_production   { shift->c->is_production(@_) }
sub load_plugin     { shift->c->load_plugin(@_) }
sub load_plugins    { shift->c->load_plugins(@_) }
sub render          { shift->c->render(@_) }
sub dump            { shift->c->dump(@_) }

sub new_query       { Dwarf::SQLBuilder->new_query }
sub new_named_query { Dwarf::SQLBuilder->new_named_query }

sub args {
	my ($self, $rules, $module, $args) = @_;
	croak 'rules must be HashRef' unless ref $rules eq 'HASH';
	my @ret = Dwarf::Data::Validator->validate($rules, $args);
	return wantarray ? ($self, $ret[0]) : $ret[0];
}

sub ret {
	my ($self, $rules, $value) = @_;
	croak 'rules must be specified' unless defined $rules;
	my @ret = Dwarf::Data::Validator->validate({ return_value => $rules }, { return_value => $value });
	return wantarray ? ($ret[0]->{return_value}) : $ret[0]->{return_value};
}

sub model {
	my $self = shift;
	my $package = $self->_complete_package_name(shift, $self->model_prefix);
	$self->context->modules->{$package} //= $self->create_model($package, @_);
}

sub repository {
	my $self = shift;
	my $package = $self->_complete_package_name(shift, $self->repository_prefix);
	$self->context->modules->{$package} //= $self->create_repository($package, @_);
}

sub qbuilder {
	my $self = shift;
	my $package = $self->_complete_package_name(shift, $self->qbuilder_prefix);
	$self->context->modules->{$package} //= $self->create_qbuilder($package, @_);
}

sub usecase {
	my $self = shift;
	my $package = $self->_complete_package_name(shift, $self->usecase_prefix);
	$self->context->modules->{$package} //= $self->create_usecase($package, @_);
}

sub presenter {
	my $self = shift;
	my $package = $self->_complete_package_name(shift, $self->presenter_prefix);
	$self->context->modules->{$package} //= $self->create_presenter($package, @_);
}

sub create_model {
	my $self = shift;
	$self->_check_permission('model');
	my $package = $self->_complete_package_name(shift, $self->model_prefix);
	$self->_create_module($package, @_);
}

sub create_repository {
	my $self = shift;
	$self->_check_permission('repository');
	my $package = $self->_complete_package_name(shift, $self->repository_prefix);
	$self->_create_module($package, @_);
}

sub create_qbuilder {
	my $self = shift;
	$self->_check_permission('qbuilder');
	my $package = $self->_complete_package_name(shift, $self->qbuilder_prefix);
	$self->_create_module($package, @_);
}

sub create_usecase {
	my $self = shift;
	$self->_check_permission('usecase');
	my $package = $self->_complete_package_name(shift, $self->usecase_prefix);
	$self->_create_module($package, @_);
}

sub create_presenter {
	my $self = shift;
	$self->_check_permission('presenter');
	my $package = $self->_complete_package_name(shift, $self->presenter_prefix);
	$self->_create_module($package, @_);
}

sub _create_module {
	my $self = shift;
	my $package = shift;

	dwarf_log "create module: $package";

	load_class($package);
	my $module = $package->new(context => $self->context, @_);
	weaken $module->{context};
	$module->init($self->context);
	return $module;
}

sub _complete_package_name {
	my ($self, $package, $prefix) = @_;

	croak "package name must be specified to create module."
		unless defined $package;

	unless ($package =~ m/^$prefix/) {
		$package = $prefix . '::' . $package;
	}
	return $package;
}

sub _check_permission {
	my ($self, $method) = @_;

	my $type = ref($self->module);

	for ($type) {
		if (/^App::Controller::/) {
			$self->_check_methods($method => [qw/usecase model/]) # model は外したい
				or croak "$method is not allowed in Controller";
		}
		if (/^App::Model::/) {
			$self->_check_methods($method => [qw/model repository qbuilder/])
				or croak "$method is not allowed in Model";
		}
		if (/^App::Repository::/) {
			$self->_check_methods($method => [qw/model repository qbuilder/])
				or croak "$method is not allowed in Repository";
		}
		if (/^App::QueryBuilder::/) {
			$self->_check_methods($method => [qw/model repository qbuilder/]) # model / repository は外したい
				or croak "$method is not allowed in QueryBuilder";
		}
		if (/^App::Usecase::/) {
			$self->_check_methods($method => [qw/model repository qbuilder presenter/])
				or croak "$method is not allowed in Usecase";
		}
		if (/^App::Presenter::/) {
			$self->_check_methods($method => [qw/model repository presenter/]) # model / repository は外したい
				or croak "$method is not allowed in Presenter";
		}
	}
}

sub _check_methods {
	my ($self, $method, $methods) = @_;

	unless (grep { $method eq $_ } @{ $methods }) {
		return 0;
	}

	return 1;
}

sub export_symbols {
	my ($self, $to) = @_;

	no strict 'refs';
	no warnings 'redefine';
	my $super = *{"${to}::ISA"}{ARRAY};
	if ($super && $super->[0]) {
		$self->export_symbols($super->[0]);
	}

	for my $f (@FUNC) {
		*{"${to}::${f}"} = sub {
			# OO インターフェース　で呼ばれた時対策
			shift if defined $_[0] and $_[0] eq $self->module;
			return $self->module if $f eq 'self';
			$self->$f(@_)
		};
	}
}

sub delete_symbols {
	my ($self, $from) = @_;

	no strict 'refs';
	no warnings 'redefine';
	my $super = *{"${from}::ISA"}{ARRAY};
	if ($super && $super->[0]) {
		$self->delete_symbols($super->[0]);
	}

	for my $f (@FUNC) {
		*{"${from}::${f}"} = sub {};
	}
}

1;
