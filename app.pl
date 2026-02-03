#!/usr/bin/env perl
use strict;
use warnings;

use Mojolicious::Lite;
use Cpanel::JSON::XS qw(encode_json decode_json);
use File::Path qw(make_path);
use File::Slurp qw(read_file write_file);
use POSIX qw(strftime);

# Use local SDK without installing it globally
use lib '/home/wsl/dedalus-sdk-perl/lib';
use Dedalus;

my $data_dir = 'data';
my $data_file = "$data_dir/posts.json";
make_path($data_dir);

sub load_posts {
    return [] unless -f $data_file;
    my $json = read_file($data_file);
    return decode_json($json);
}

sub save_posts {
    my ($posts) = @_;
    write_file($data_file, encode_json($posts));
}

helper dedalus => sub {
    return Dedalus::Client->new(api_key => $ENV{DEDALUS_API_KEY});
};

get '/' => sub {
    my $c = shift;
    my $posts = load_posts();
    $c->stash(posts => $posts);
    $c->render(template => 'index');
};

post '/post' => sub {
    my $c = shift;
    my $author = $c->param('author') // 'anon';
    my $text   = $c->param('text')   // '';

    my $posts = load_posts();
    my $id = scalar(@$posts) + 1;

    my $reply = 'No reply generated.';
    eval {
        my $model = $ENV{DEDALUS_MODEL} || 'openai/gpt-5-nano';
        my $completion = $c->dedalus->chat->completions->create(
            model => $model,
            messages => [
                { role => 'system', content => 'You are a friendly forum moderator. Reply briefly and helpfully.' },
                { role => 'user',   content => "New post from $author: $text" },
            ],
        );
        $reply = $completion->choices->[0]->message->content // $reply;
        1;
    } or do {
        my $err = $@ || 'unknown error';
        $reply = "AI error: $err";
    };

    push @$posts, {
        id        => $id,
        author    => $author,
        text      => $text,
        created   => strftime('%Y-%m-%d %H:%M:%S', localtime),
        ai_reply  => $reply,
    };

    save_posts($posts);
    return $c->redirect_to('/');
};

app->start;

__DATA__

@@ index.html.ep
% layout 'default';
% title 'Dedalus Forum Demo';
<h1>Dedalus Forum Demo</h1>

<form method="post" action="/post">
  <p><input name="author" placeholder="Your name" /></p>
  <p><textarea name="text" rows="4" cols="60" placeholder="Write a post..."></textarea></p>
  <p><button type="submit">Post</button></p>
</form>

<hr />

% for my $post (@$posts) {
  <div style="margin-bottom: 1.5rem;">
    <strong>#<%= $post->{id} %></strong>
    <em><%= $post->{author} %></em>
    <span>— <%= $post->{created} %></span>
    <p><%= $post->{text} %></p>
    <p><strong>AI reply:</strong> <%= $post->{ai_reply} %></p>
  </div>
% }

@@ layouts/default.html.ep
<!doctype html>
<html>
  <head><title><%= title %></title></head>
  <body><%= content %></body>
</html>
