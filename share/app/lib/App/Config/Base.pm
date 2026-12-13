package App::Config::Base;
use Dwarf::Pragma;
use parent 'Dwarf::Config::Env';

sub env_prefix { '<APP_NAME_UC>_' }

1;
