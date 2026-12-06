// Public values only (the publishable key is designed to ship inside apps; access is enforced by RLS).
const supabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: 'https://jfugpvnbkvpifsdmpvwa.supabase.co');
const supabaseKey = String.fromEnvironment('SUPABASE_KEY', defaultValue: 'PUT_PUBLISHABLE_KEY_HERE');
